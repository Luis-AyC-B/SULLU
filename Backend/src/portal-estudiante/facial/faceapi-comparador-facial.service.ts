import { Injectable, Logger } from '@nestjs/common';
import { createRequire } from 'module';
import { dirname, join, sep } from 'path';
import * as jpeg from 'jpeg-js';
import { PNG } from 'pngjs';
import * as tf from '@tensorflow/tfjs';
import { setThreadsCount, setWasmPaths } from '@tensorflow/tfjs-backend-wasm';
import * as faceapi from '@vladmandic/face-api/dist/face-api.node-wasm.js';
import {
  ComparadorFacial,
  ResultadoComparacionFacial,
  ResultadoDeteccionRostros,
} from './comparador-facial.interface';

const requireDesdeArchivo = createRequire(__filename);

const TAMANO_MAXIMO_BYTES = 2 * 1024 * 1024;
const LADO_MINIMO = 80;
const PIXELES_MAXIMOS = 16_000_000;
const LADO_MAXIMO_PROCESO = 1280;
const ROSTRO_MINIMO = 40;
const CONFIANZA_MINIMA = 0.5;
const RELACION_MAXIMA = 4;
const MAXIMO_ROSTROS_DETECTAR = 10;

const MENSAJE_MOTOR_CARGADO = 'Motor facial face-api (WASM) cargado';
const MENSAJE_MOTOR_ERROR =
  'No se pudo inicializar el motor facial face-api (WASM)';

type FormatoImagen = 'jpeg' | 'png';

interface DimensionesImagen {
  ancho: number;
  alto: number;
  formato: FormatoImagen;
}

interface ImagenDecodificada {
  ancho: number;
  alto: number;
  datos: Uint8Array;
}

interface AnalisisImagen {
  cantidadRostros: number;
  descriptor: Float32Array | null;
}

export class ImagenFacialInvalidaError extends Error {
  constructor(mensaje: string) {
    super(mensaje);
    this.name = 'ImagenFacialInvalidaError';
  }
}

function esJpeg(buffer: Buffer): boolean {
  return buffer.length >= 2 && buffer[0] === 0xff && buffer[1] === 0xd8;
}

function esPng(buffer: Buffer): boolean {
  const firmaPng = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  return (
    buffer.length >= firmaPng.length &&
    firmaPng.every((byte, indice) => buffer[indice] === byte)
  );
}

function dimensionesJpeg(
  buffer: Buffer,
): { ancho: number; alto: number } | null {
  let indice = 2;

  while (indice + 9 < buffer.length) {
    if (buffer[indice] !== 0xff) {
      indice += 1;
      continue;
    }

    while (indice < buffer.length && buffer[indice] === 0xff) {
      indice += 1;
    }
    if (indice >= buffer.length) break;

    const marcador = buffer[indice];
    indice += 1;

    // Marcadores sin longitud (SOI, EOI, RSTn) o inicio de scan.
    if (marcador === 0xd8 || marcador === 0xd9) continue;
    if (marcador === 0xda) break;
    if (marcador >= 0xd0 && marcador <= 0xd7) continue;

    if (indice + 1 >= buffer.length) break;
    const longitud = buffer.readUInt16BE(indice);
    if (longitud < 2 || indice + longitud > buffer.length) break;

    const esSof =
      marcador >= 0xc0 &&
      marcador <= 0xcf &&
      marcador !== 0xc4 &&
      marcador !== 0xc8 &&
      marcador !== 0xcc;

    if (esSof) {
      if (indice + 7 >= buffer.length) return null;
      return {
        alto: buffer.readUInt16BE(indice + 3),
        ancho: buffer.readUInt16BE(indice + 5),
      };
    }

    indice += longitud;
  }

  return null;
}

function dimensionesPng(
  buffer: Buffer,
): { ancho: number; alto: number } | null {
  if (buffer.length < 24) return null;
  if (buffer.toString('ascii', 12, 16) !== 'IHDR') return null;
  return {
    ancho: buffer.readUInt32BE(16),
    alto: buffer.readUInt32BE(20),
  };
}

function validarCabecera(buffer: Buffer): DimensionesImagen {
  if (!buffer || buffer.length === 0) {
    throw new ImagenFacialInvalidaError('La imagen está vacía');
  }
  if (buffer.length > TAMANO_MAXIMO_BYTES) {
    throw new ImagenFacialInvalidaError(
      'La imagen supera el tamaño máximo permitido de 2 MB',
    );
  }

  let formato: FormatoImagen;
  let dimensiones: { ancho: number; alto: number } | null;

  if (esJpeg(buffer)) {
    formato = 'jpeg';
    dimensiones = dimensionesJpeg(buffer);
  } else if (esPng(buffer)) {
    formato = 'png';
    dimensiones = dimensionesPng(buffer);
  } else {
    throw new ImagenFacialInvalidaError(
      'El contenido no corresponde a una imagen JPEG o PNG válida',
    );
  }

  if (!dimensiones || !dimensiones.ancho || !dimensiones.alto) {
    throw new ImagenFacialInvalidaError(
      'No se pudieron leer las dimensiones reales de la imagen',
    );
  }

  const { ancho, alto } = dimensiones;
  if (ancho < LADO_MINIMO || alto < LADO_MINIMO) {
    throw new ImagenFacialInvalidaError(
      `La imagen debe tener al menos ${LADO_MINIMO} px por lado`,
    );
  }
  if (ancho > PIXELES_MAXIMOS || alto > PIXELES_MAXIMOS) {
    throw new ImagenFacialInvalidaError(
      'Las dimensiones de la imagen exceden el máximo permitido',
    );
  }
  if (ancho * alto > PIXELES_MAXIMOS) {
    throw new ImagenFacialInvalidaError(
      'La imagen supera el máximo de 16 megapíxeles',
    );
  }

  const relacion = ancho / alto;
  if (relacion > RELACION_MAXIMA || relacion < 1 / RELACION_MAXIMA) {
    throw new ImagenFacialInvalidaError(
      'La imagen tiene una relación de aspecto desproporcionada',
    );
  }

  return { ancho, alto, formato };
}

function decodificarImagen(
  buffer: Buffer,
  dimensiones: DimensionesImagen,
): ImagenDecodificada {
  try {
    if (dimensiones.formato === 'jpeg') {
      const decodificada = jpeg.decode(buffer, {
        useTArray: true,
        formatAsRGBA: true,
        tolerantDecoding: false,
        maxResolutionInMP: 16,
        maxMemoryUsageInMB: 256,
      });
      if (
        decodificada.width !== dimensiones.ancho ||
        decodificada.height !== dimensiones.alto
      ) {
        throw new ImagenFacialInvalidaError(
          'Las dimensiones decodificadas no coinciden con la cabecera',
        );
      }
      return {
        ancho: decodificada.width,
        alto: decodificada.height,
        datos: decodificada.data,
      };
    }

    const decodificada = PNG.sync.read(buffer);
    if (
      decodificada.width !== dimensiones.ancho ||
      decodificada.height !== dimensiones.alto
    ) {
      throw new ImagenFacialInvalidaError(
        'Las dimensiones decodificadas no coinciden con la cabecera',
      );
    }
    return {
      ancho: decodificada.width,
      alto: decodificada.height,
      datos: decodificada.data,
    };
  } catch (error: unknown) {
    if (error instanceof ImagenFacialInvalidaError) throw error;
    throw new ImagenFacialInvalidaError(
      'La imagen está corrupta o no se pudo decodificar',
    );
  }
}

function redimensionarRgba(imagen: ImagenDecodificada): ImagenDecodificada {
  const ladoMayor = Math.max(imagen.ancho, imagen.alto);
  if (ladoMayor <= LADO_MAXIMO_PROCESO) return imagen;

  const escala = LADO_MAXIMO_PROCESO / ladoMayor;
  const nuevoAncho = Math.max(1, Math.round(imagen.ancho * escala));
  const nuevoAlto = Math.max(1, Math.round(imagen.alto * escala));
  const destino = new Uint8Array(nuevoAncho * nuevoAlto * 4);

  for (let y = 0; y < nuevoAlto; y += 1) {
    const origenY = Math.min(
      imagen.alto - 1,
      Math.max(0, (y + 0.5) * (imagen.alto / nuevoAlto) - 0.5),
    );
    const y0 = Math.floor(origenY);
    const y1 = Math.min(imagen.alto - 1, y0 + 1);
    const pesoY = origenY - y0;

    for (let x = 0; x < nuevoAncho; x += 1) {
      const origenX = Math.min(
        imagen.ancho - 1,
        Math.max(0, (x + 0.5) * (imagen.ancho / nuevoAncho) - 0.5),
      );
      const x0 = Math.floor(origenX);
      const x1 = Math.min(imagen.ancho - 1, x0 + 1);
      const pesoX = origenX - x0;

      const i00 = (y0 * imagen.ancho + x0) * 4;
      const i10 = (y0 * imagen.ancho + x1) * 4;
      const i01 = (y1 * imagen.ancho + x0) * 4;
      const i11 = (y1 * imagen.ancho + x1) * 4;
      const destinoIndice = (y * nuevoAncho + x) * 4;

      for (let canal = 0; canal < 4; canal += 1) {
        const superior =
          imagen.datos[i00 + canal] * (1 - pesoX) +
          imagen.datos[i10 + canal] * pesoX;
        const inferior =
          imagen.datos[i01 + canal] * (1 - pesoX) +
          imagen.datos[i11 + canal] * pesoX;
        destino[destinoIndice + canal] = Math.round(
          superior * (1 - pesoY) + inferior * pesoY,
        );
      }
    }
  }

  return { ancho: nuevoAncho, alto: nuevoAlto, datos: destino };
}

function construirTensorRgb(imagen: ImagenDecodificada) {
  const cantidadPixeles = imagen.ancho * imagen.alto;
  const rgb = new Float32Array(cantidadPixeles * 3);

  for (let pixel = 0; pixel < cantidadPixeles; pixel += 1) {
    const origen = pixel * 4;
    const destino = pixel * 3;
    rgb[destino] = imagen.datos[origen];
    rgb[destino + 1] = imagen.datos[origen + 1];
    rgb[destino + 2] = imagen.datos[origen + 2];
  }

  return faceapi.tf.tensor3d(rgb, [imagen.alto, imagen.ancho, 3], 'float32');
}

function validarTamanoRostro(ancho: number, alto: number): void {
  if (Math.max(ancho, alto) < ROSTRO_MINIMO) {
    throw new ImagenFacialInvalidaError(
      `El rostro detectado es demasiado pequeño (mínimo ${ROSTRO_MINIMO} px)`,
    );
  }
}

/**
 * Similitud facial basada en la distancia euclidiana entre los descriptores
 * de 128 dimensiones de FaceRecognitionNet.
 *
 * FaceAPI usa distancia euclidiana (no coseno) para comparar descriptores.
 * La conversión 1 - distancia se acota al intervalo [0, 1] para respetar el
 * contrato existente. El umbral HU23_FACE_THRESHOLD debe recalibrarse con
 * fotografías reales antes de desplegar; el valor 0.45 es solo el valor
 * heredado del motor anterior.
 */
export function calcularSimilitudFacial(
  descriptorBase: Float32Array,
  descriptorNueva: Float32Array,
): number {
  if (
    descriptorBase.length === 0 ||
    descriptorBase.length !== descriptorNueva.length
  ) {
    throw new Error('Los descriptores faciales no son comparables');
  }

  let sumaCuadrados = 0;
  for (let indice = 0; indice < descriptorBase.length; indice += 1) {
    const diferencia = descriptorBase[indice] - descriptorNueva[indice];
    sumaCuadrados += diferencia * diferencia;
  }

  const similitud = 1 - Math.sqrt(sumaCuadrados);
  return Math.max(0, Math.min(1, similitud));
}

function resolverDirectorioPaquete(paquete: string): string {
  return dirname(requireDesdeArchivo.resolve(`${paquete}/package.json`));
}

@Injectable()
export class FaceApiComparadorFacial implements ComparadorFacial {
  private readonly logger = new Logger(FaceApiComparadorFacial.name);
  private motorListo: Promise<void> | null = null;
  private cola: Promise<void> = Promise.resolve();

  async comparar(
    base: Buffer,
    nueva: Buffer,
  ): Promise<ResultadoComparacionFacial> {
    try {
      return await this.enCola(async () => {
        const baseAnalizada = await this.analizar(base, true);
        const nuevaAnalizada = await this.analizar(nueva, true);

        if (
          baseAnalizada.cantidadRostros !== 1 ||
          nuevaAnalizada.cantidadRostros !== 1 ||
          !baseAnalizada.descriptor ||
          !nuevaAnalizada.descriptor
        ) {
          return {
            similitud: null,
            rostrosDetectados: nuevaAnalizada.cantidadRostros,
            rostrosDetectadosBase: baseAnalizada.cantidadRostros,
          };
        }

        return {
          similitud: calcularSimilitudFacial(
            baseAnalizada.descriptor,
            nuevaAnalizada.descriptor,
          ),
          rostrosDetectados: 1,
          rostrosDetectadosBase: 1,
        };
      });
    } catch (error: unknown) {
      if (error instanceof ImagenFacialInvalidaError) {
        this.logger.warn(`Imagen facial inválida: ${error.message}`);
        return {
          similitud: null,
          rostrosDetectados: 0,
          rostrosDetectadosBase: 0,
          error: error.message,
        };
      }
      throw error;
    }
  }

  async detectarRostros(imagen: Buffer): Promise<ResultadoDeteccionRostros> {
    try {
      return await this.enCola(async () => {
        const analizada = await this.analizar(imagen, false);
        return { rostrosDetectados: analizada.cantidadRostros };
      });
    } catch (error: unknown) {
      if (error instanceof ImagenFacialInvalidaError) {
        this.logger.warn(`Imagen facial inválida: ${error.message}`);
        return { rostrosDetectados: 0 };
      }
      throw error;
    }
  }

  private enCola<T>(tarea: () => Promise<T>): Promise<T> {
    const resultado = this.cola.then(tarea, tarea);
    this.cola = resultado.then(
      () => undefined,
      () => undefined,
    );
    return resultado;
  }

  private async asegurarMotor(): Promise<void> {
    if (!this.motorListo) {
      this.motorListo = this.inicializarMotor().catch((error: unknown) => {
        this.motorListo = null;
        const detalle =
          error instanceof Error ? error.stack || error.message : String(error);
        this.logger.error(MENSAJE_MOTOR_ERROR, detalle);
        throw error;
      });
    }
    return this.motorListo;
  }

  private async inicializarMotor(): Promise<void> {
    const directorioWasm = join(
      resolverDirectorioPaquete('@tensorflow/tfjs-backend-wasm'),
      'dist',
    );
    setWasmPaths(`${directorioWasm}${sep}`);
    // Un solo hilo: las peticiones ya se serializan y se evita competir por CPU.
    setThreadsCount(1);

    const backendActivo = await tf.setBackend('wasm');
    if (!backendActivo || tf.getBackend() !== 'wasm') {
      throw new Error('El backend WASM de TensorFlow.js no está disponible');
    }
    await tf.ready();

    const directorioModelos = join(
      resolverDirectorioPaquete('@vladmandic/face-api'),
      'model',
    );

    await Promise.all([
      faceapi.nets.ssdMobilenetv1.loadFromDisk(directorioModelos),
      faceapi.nets.faceLandmark68Net.loadFromDisk(directorioModelos),
      faceapi.nets.faceRecognitionNet.loadFromDisk(directorioModelos),
    ]);

    this.logger.log(MENSAJE_MOTOR_CARGADO);
  }

  private async analizar(
    imagen: Buffer,
    conDescriptor: boolean,
  ): Promise<AnalisisImagen> {
    const dimensiones = validarCabecera(imagen);
    await this.asegurarMotor();

    const decodificada = redimensionarRgba(
      decodificarImagen(imagen, dimensiones),
    );
    const tensor = construirTensorRgb(decodificada);
    const opciones = new faceapi.SsdMobilenetv1Options({
      minConfidence: CONFIANZA_MINIMA,
      maxResults: MAXIMO_ROSTROS_DETECTAR,
    });

    try {
      if (!conDescriptor) {
        const detecciones = await faceapi.detectAllFaces(tensor, opciones);
        if (detecciones.length === 1) {
          validarTamanoRostro(
            detecciones[0].box.width,
            detecciones[0].box.height,
          );
        }
        return {
          cantidadRostros: detecciones.length,
          descriptor: null,
        };
      }

      const detecciones = await faceapi
        .detectAllFaces(tensor, opciones)
        .withFaceLandmarks()
        .withFaceDescriptors();

      if (detecciones.length !== 1) {
        return {
          cantidadRostros: detecciones.length,
          descriptor: null,
        };
      }

      const deteccion = detecciones[0];
      validarTamanoRostro(
        deteccion.detection.box.width,
        deteccion.detection.box.height,
      );

      return {
        cantidadRostros: 1,
        descriptor: deteccion.descriptor,
      };
    } finally {
      tensor.dispose();
    }
  }
}
