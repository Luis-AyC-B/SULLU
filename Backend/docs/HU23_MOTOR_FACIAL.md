# HU23 — Motor facial Node.js + WASM

## Arquitectura

El reconocimiento facial de HU23 ya no depende de Python ni de procesos externos.
La implementación vive en:

- `src/portal-estudiante/facial/faceapi-comparador-facial.service.ts`
- `src/portal-estudiante/facial/faceapi-comparador-facial.spec.ts`

El servicio implementa `ComparadorFacial` y se registra como
`COMPARADOR_FACIAL_TOKEN` en `comparador-facial.module.ts`.

Componentes:

- `@vladmandic/face-api/dist/face-api.node-wasm.js`
- TensorFlow.js 4.22 con `@tensorflow/tfjs-backend-wasm`
- Modelos `ssd_mobilenetv1`, `face_landmark_68` y `face_recognition`
- Decodificación JPEG/PNG con `jpeg-js` y `pngjs`

Los modelos se cargan una sola vez, de forma perezosa, desde el directorio
`model/` que incluye el paquete npm `@vladmandic/face-api`. No se descargan
modelos en tiempo de ejecución ni se requiere Internet para inicializar el
motor. Los binarios `.wasm` se resuelven desde
`@tensorflow/tfjs-backend-wasm/dist`.

Al inicializarse, el motor registra:

```text
Motor facial face-api (WASM) cargado
```

Como la inicialización es perezosa, el mensaje aparece en la primera operación
facial, no necesariamente al arrancar NestJS.

## Límites de imagen

- Tamaño máximo: 2 MB.
- Formatos: JPEG y PNG, verificados por contenido (magic bytes), no por MIME.
- Lado mínimo: 80 px.
- Máximo: 16 megapíxeles.
- Relación de aspecto máxima: 4:1.
- Lado máximo de procesamiento: 1280 px (redimensionado bilineal en memoria).
- Rostro mínimo: 40 px.
- Confianza mínima de SSD MobileNet: 0.5.
- Debe existir exactamente un rostro.

Las peticiones se serializan por instancia del servicio para controlar CPU y
memoria. Cada tensor de entrada se libera en un bloque `finally`.

## Similitud y calibración

FaceAPI usa descriptores de 128 dimensiones y distancia euclidiana. La
similitud expuesta es:

```text
similitud = max(0, min(1, 1 - distanciaEuclidiana))
```

Esto **no** es la similitud coseno de SFace. `HU23_FACE_THRESHOLD` se conserva
con su valor heredado de `0.45`, pero debe recalibrarse antes de desplegar.

Mediciones locales de referencia con fixtures autorizados que no se versionan
(`grace_hopper.jpg` y `astronaut.png`):

| Caso | Similitud |
| --- | --- |
| Misma imagen | 1.000 |
| Misma persona recomprimida | 0.909 |
| Personas distintas | 0.347 |

Estas mediciones son una comprobación de humo, no una calibración estadística.
Antes de producción se recomienda:

1. Reunir pares reales de la misma persona (distintas poses, luz y compresión).
2. Reunir pares de personas distintas.
3. Calcular la distribución de similitudes y elegir el umbral con un criterio de
   falsos positivos/falsos negativos aceptable para el examen.
4. Configurar `HU23_FACE_THRESHOLD` por entorno, sin cambiar el valor por
   defecto del código de forma silenciosa.

## Despliegue

- Node.js 20.19.x (el proyecto declara `>=20.19.0 <21.0.0`).
- Incluir `node_modules` de producción con:
  - `@vladmandic/face-api` (incluye `model/*.bin` y `model/*.json`)
  - `@tensorflow/tfjs`, `@tensorflow/tfjs-backend-wasm` (incluye `dist/*.wasm`)
  - `jpeg-js`, `pngjs`
- No se requieren binarios nativos, Python, OpenCV ni servicios externos.
- No se requieren archivos temporales ni escritura en disco para comparar.
- Verificar que el artefacto compilado (`dist/`) pueda resolver los paquetes
  anteriores desde `node_modules`.

## Comportamiento de error

- Motor no disponible o error de inicialización: el servicio propaga el error;
  `QrExamenService` y `ValidadorFotoFacialService` lo convierten en 503.
- Imagen inválida en `comparar`: se devuelve `similitud: null` con `error`; el
  flujo de QR actual lo expone como 503 (contrato existente sin modificar).
- Imagen inválida en `detectarRostros`: se devuelve `rostrosDetectados: 0`, por
  lo que la validación de subida responde como fotografía no válida.
- Selfie que no coincide: 403 `VERIFICACION_FALLIDA` (sin cambios).
- Nunca se devuelve una comparación exitosa ante un error del motor.

## Verificación

```bash
cd Backend
npx tsc --noEmit
npx eslint src/portal-estudiante/facial
npm run build
npx jest src/portal-estudiante/facial/faceapi-comparador-facial.spec.ts \
  src/portal-estudiante/qr-examen.service.spec.ts --runInBand
```

La prueba de integración real carga los modelos desde `node_modules` y verifica
JPEG, PNG, redimensionado y liberación de tensores. Las pruebas con rostros
reales son opcionales y usan fixtures locales que no se suben al repositorio.
