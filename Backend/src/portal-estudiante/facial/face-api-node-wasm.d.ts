// El build `node-wasm` no publica sus propios tipos, pero expone exactamente
// la misma API que el paquete principal. Se declara el subpath para poder
// importarlo sin cargar el build `node` (que requiere @tensorflow/tfjs-node).
declare module '@vladmandic/face-api/dist/face-api.node-wasm.js' {
  export * from '@vladmandic/face-api';
}
