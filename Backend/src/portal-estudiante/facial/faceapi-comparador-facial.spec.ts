import * as jpeg from 'jpeg-js';
import { PNG } from 'pngjs';
import * as tf from '@tensorflow/tfjs';
import {
  calcularSimilitudFacial,
  FaceApiComparadorFacial,
} from './faceapi-comparador-facial.service';

interface AnalisisPrueba {
  cantidadRostros: number;
  descriptor: Float32Array | null;
}

type AnalizarMock = (
  imagen: Buffer,
  conDescriptor: boolean,
) => Promise<AnalisisPrueba>;

function crearJpeg(ancho = 320, alto = 320): Buffer {
  const datos = Buffer.alloc(ancho * alto * 4);
  for (let pixel = 0; pixel < ancho * alto; pixel += 1) {
    const x = pixel % ancho;
    const y = Math.floor(pixel / ancho);
    datos[pixel * 4] = (x * 3) % 256;
    datos[pixel * 4 + 1] = (y * 3) % 256;
    datos[pixel * 4 + 2] = ((x + y) * 2) % 256;
    datos[pixel * 4 + 3] = 255;
  }
  return jpeg.encode({ data: datos, width: ancho, height: alto }, 80).data;
}

function crearPng(ancho = 320, alto = 320): Buffer {
  const png = new PNG({ width: ancho, height: alto });
  for (let pixel = 0; pixel < ancho * alto; pixel += 1) {
    const x = pixel % ancho;
    const y = Math.floor(pixel / ancho);
    png.data[pixel * 4] = (x * 2) % 256;
    png.data[pixel * 4 + 1] = (y * 2) % 256;
    png.data[pixel * 4 + 2] = 128;
    png.data[pixel * 4 + 3] = 255;
  }
  return PNG.sync.write(png);
}

function crearCabeceraJpeg(ancho: number, alto: number): Buffer {
  const cabecera = Buffer.alloc(21);
  cabecera[0] = 0xff;
  cabecera[1] = 0xd8;
  cabecera[2] = 0xff;
  cabecera[3] = 0xc0;
  cabecera.writeUInt16BE(17, 4);
  cabecera[6] = 8;
  cabecera.writeUInt16BE(alto, 7);
  cabecera.writeUInt16BE(ancho, 9);
  cabecera[11] = 3;
  return cabecera;
}

function espiarAnalisis(servicio: FaceApiComparadorFacial) {
  return jest.spyOn(
    servicio as unknown as { analizar: AnalizarMock },
    'analizar',
  );
}

describe('FaceApiComparadorFacial', () => {
  describe('validación de imágenes sin cargar el motor', () => {
    it('rechaza una imagen corrupta', async () => {
      const servicio = new FaceApiComparadorFacial();
      const corrupta = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);

      await expect(servicio.detectarRostros(corrupta)).resolves.toEqual({
        rostrosDetectados: 0,
      });
    });

    it('rechaza una imagen superior a 2 MB', async () => {
      const servicio = new FaceApiComparadorFacial();
      const gigante = Buffer.alloc(2 * 1024 * 1024 + 1);
      gigante[0] = 0xff;
      gigante[1] = 0xd8;

      await expect(servicio.detectarRostros(gigante)).resolves.toEqual({
        rostrosDetectados: 0,
      });
    });

    it('rechaza dimensiones menores al mínimo de 80 px', async () => {
      const servicio = new FaceApiComparadorFacial();

      await expect(
        servicio.detectarRostros(crearCabeceraJpeg(40, 400)),
      ).resolves.toEqual({ rostrosDetectados: 0 });
    });

    it('rechaza imágenes de más de 16 megapíxeles', async () => {
      const servicio = new FaceApiComparadorFacial();

      await expect(
        servicio.detectarRostros(crearCabeceraJpeg(5000, 5000)),
      ).resolves.toEqual({ rostrosDetectados: 0 });
    });

    it('rechaza un JPEG truncado cuando la cabecera parece válida', async () => {
      const servicio = new FaceApiComparadorFacial();
      jest
        .spyOn(
          servicio as unknown as { inicializarMotor: () => Promise<void> },
          'inicializarMotor',
        )
        .mockResolvedValue(undefined);
      const truncada = crearJpeg(200, 200).subarray(0, 100);

      await expect(servicio.detectarRostros(truncada)).resolves.toEqual({
        rostrosDetectados: 0,
      });
    });
  });

  describe('orquestación de detección y comparación', () => {
    it('devuelve el conteo de un único rostro', async () => {
      const servicio = new FaceApiComparadorFacial();
      const analizar = espiarAnalisis(servicio);
      analizar.mockResolvedValue({ cantidadRostros: 1, descriptor: null });

      await expect(
        servicio.detectarRostros(Buffer.from('imagen')),
      ).resolves.toEqual({
        rostrosDetectados: 1,
      });
    });

    it('informa múltiples rostros sin calcular similitud', async () => {
      const servicio = new FaceApiComparadorFacial();
      const analizar = espiarAnalisis(servicio);
      const base = Buffer.from('base');
      const nueva = Buffer.from('nueva');

      analizar.mockImplementation((imagen) =>
        Promise.resolve(
          imagen === base
            ? { cantidadRostros: 1, descriptor: new Float32Array([1, 0]) }
            : { cantidadRostros: 2, descriptor: null },
        ),
      );

      await expect(servicio.comparar(base, nueva)).resolves.toEqual({
        similitud: null,
        rostrosDetectados: 2,
        rostrosDetectadosBase: 1,
      });
    });

    it('calcula similitud 1 para la misma persona', async () => {
      const servicio = new FaceApiComparadorFacial();
      const analizar = espiarAnalisis(servicio);
      analizar.mockResolvedValue({
        cantidadRostros: 1,
        descriptor: new Float32Array([1, 0, 0]),
      });

      const resultado = await servicio.comparar(
        Buffer.from('base'),
        Buffer.from('nueva'),
      );

      expect(resultado).toEqual({
        similitud: 1,
        rostrosDetectados: 1,
        rostrosDetectadosBase: 1,
      });
    });

    it('calcula similitud baja para personas diferentes', async () => {
      const servicio = new FaceApiComparadorFacial();
      const analizar = espiarAnalisis(servicio);
      const base = Buffer.from('base');
      const nueva = Buffer.from('nueva');

      analizar.mockImplementation((imagen) =>
        Promise.resolve({
          cantidadRostros: 1,
          descriptor:
            imagen === base
              ? new Float32Array([1, 0, 0])
              : new Float32Array([0, 1, 0]),
        }),
      );

      const resultado = await servicio.comparar(base, nueva);

      expect(resultado.similitud).toBe(0);
      expect(resultado.rostrosDetectados).toBe(1);
      expect(resultado.rostrosDetectadosBase).toBe(1);
    });

    it('no convierte un error de inicialización en comparación exitosa', async () => {
      const servicio = new FaceApiComparadorFacial();
      jest
        .spyOn(
          servicio as unknown as { inicializarMotor: () => Promise<void> },
          'inicializarMotor',
        )
        .mockRejectedValue(new Error('Motor caído'));

      await expect(
        servicio.comparar(crearJpeg(200, 200), crearJpeg(200, 200)),
      ).rejects.toThrow('Motor caído');
    });

    it('serializa el procesamiento concurrente', async () => {
      const servicio = new FaceApiComparadorFacial();
      const analizar = espiarAnalisis(servicio);
      let activos = 0;
      let maximoActivos = 0;

      analizar.mockImplementation(async () => {
        activos += 1;
        maximoActivos = Math.max(maximoActivos, activos);
        await new Promise((resolver) => setTimeout(resolver, 20));
        activos -= 1;
        return { cantidadRostros: 1, descriptor: null };
      });

      await Promise.all([
        servicio.detectarRostros(Buffer.from('uno')),
        servicio.detectarRostros(Buffer.from('dos')),
        servicio.detectarRostros(Buffer.from('tres')),
      ]);

      expect(maximoActivos).toBe(1);
    });
  });

  describe('similitud euclidiana', () => {
    it('acota el resultado al intervalo [0, 1]', () => {
      expect(
        calcularSimilitudFacial(
          new Float32Array([0, 0]),
          new Float32Array([0, 0]),
        ),
      ).toBe(1);
      expect(
        calcularSimilitudFacial(
          new Float32Array([0, 0]),
          new Float32Array([1, 1]),
        ),
      ).toBe(0);
    });
  });

  describe('integración real con modelos face-api (WASM)', () => {
    jest.setTimeout(120000);

    const servicio = new FaceApiComparadorFacial();

    it('decodifica JPEG y PNG válidos y no detecta rostros en imágenes sintéticas', async () => {
      const jpegSintetico = crearJpeg(320, 320);
      const pngSintetico = crearPng(320, 320);

      await expect(servicio.detectarRostros(jpegSintetico)).resolves.toEqual({
        rostrosDetectados: 0,
      });
      await expect(servicio.detectarRostros(pngSintetico)).resolves.toEqual({
        rostrosDetectados: 0,
      });
    });

    it('redimensiona imágenes con lado mayor a 1280 px', async () => {
      const grande = crearJpeg(1800, 1400);

      await expect(servicio.detectarRostros(grande)).resolves.toEqual({
        rostrosDetectados: 0,
      });
    });

    it('libera los tensores de entrada después de cada análisis', async () => {
      await servicio.detectarRostros(crearJpeg(200, 200));
      const lineaBase = tf.memory().numTensors;

      await servicio.detectarRostros(crearJpeg(200, 200));
      expect(tf.memory().numTensors).toBe(lineaBase);

      await servicio.detectarRostros(crearPng(200, 200));
      expect(tf.memory().numTensors).toBe(lineaBase);
    });
  });
});
