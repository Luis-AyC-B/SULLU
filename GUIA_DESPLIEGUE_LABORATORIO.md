# Guía Completa de Despliegue en Laboratorio — EXACONTROL (Grupo SULLU)

Documento operativo para el encargado del equipo que irá al **Laboratorio de Cómputo (UMSS)** a completar la puesta en marcha de **EXACONTROL** en el servidor **WebTIS** (`https://sullu.tis.cs.umss.edu.bo`).

---

## 1. Resumen de lo que YA está listo vs. lo que falta

### Ya desplegado y verificado en WebTIS
- **Base de datos PostgreSQL (`sullu_db` en `PostgreSQL 15.19`):**
  - Creada e inicializada con las **35 tablas** del sistema, índices, restricciones, tabla `_prisma_migrations`, archivo de eliminados (`archivo_registros_hu21`) y triggers de auditoría HU21.
  - Seed UMSS cargado (`15` módulos, `40` permisos, `5` roles base, `10` usuarios incluyendo `admin@exacontrol.com` y `9` docentes, `5` facultades, `15` carreras, `81` materias, `20` ambientes, `10` horarios fijos).
  - La contraseña de `admin@exacontrol.com` ya fue actualizada en `sullu_db` con hash `bcrypt`.
  - **No es necesario volver a ejecutar scripts SQL** en el laboratorio (salvo que necesiten reiniciar datos).
- **Paquete listo para subir (`deploy_package.zip`, 9.94 MB):**
  - Ubicado en la raíz del proyecto: `C:\sullu\SULLU\deploy_package.zip`.
  - Contiene el build compilado de `Backend/dist`, `Backend/prisma`, el build compilado de `Frontend/.next`, `Frontend/public`, los archivos `.env.production` configurados para `sullu_db` y `https://sullu.tis.cs.umss.edu.bo`, `ecosystem.config.cjs` (PM2), `database/schema_postgres.sql` y `deploy/public_html.htaccess`.
  - *Nota:* Se excluyó `node_modules` de Windows a propósito para que en el laboratorio se instalen los binarios nativos de Linux (`bcrypt` y motor Prisma para Debian).

### Qué falta completar presencialmente en el laboratorio
1. Subir `deploy_package.zip` al servidor (por FTP interno o `net2ftp`) fuera de `public_html/`.
2. Instalar dependencias Linux con **Node 20.19.0** (`npm ci --omit=dev` y `npx prisma generate`).
3. Arrancar y dejar corriendo los procesos Node (`Backend` y `Frontend`).
4. Conectar Apache con ambos procesos mediante proxy reverso (`public_html/.htaccess` o VirtualHost).
5. Probar el sistema completo en vivo desde el navegador.

---

## 2. Arquitectura objetivo en WebTIS

```text
Internet / Navegador (HTTPS)
   │
   ▼
Apache 2.4.62 (https://sullu.tis.cs.umss.edu.bo)
   ├── /net2ftp/*       ──► Cliente web FTP de WebTIS (no tocar)
   ├── /phppgadmin/*    ──► Cliente PostgreSQL de WebTIS (no tocar)
   ├── /backend/*       ──► Proxy a http://127.0.0.1:3001  (NestJS API + /uploads + /health)
   └── /*               ──► Proxy a http://127.0.0.1:3000  (Next.js + NextAuth /api/auth/*)
                                      │
                                      ▼ (BACKEND_INTERNAL_URL=http://127.0.0.1:3001)
                              NestJS Backend (:3001)
                                      │
                                      ▼ (localhost:5432)
                           PostgreSQL 15.19 (sullu_db)
```

> **Ventaja de esta arquitectura:** El Frontend ya fue compilado con `NEXT_PUBLIC_API_URL=https://sullu.tis.cs.umss.edu.bo/backend`. Si el puerto interno `3001` estuviera ocupado por otro grupo en el servidor y hubiera que cambiarlo (por ejemplo a `3101`), **NO hace falta recompilar el Frontend**: solo se ajusta el puerto en `Backend/.env`, `Frontend/.env` (`BACKEND_INTERNAL_URL`), `ecosystem.config.cjs` y el proxy de Apache.

---

## 3. Checklist: qué llevar mañana al laboratorio

- [ ] Archivo `C:\sullu\SULLU\deploy_package.zip` (en pendrive o subido a Drive/nube para descargarlo en la PC del lab).
- [ ] Copia del PDF oficial **`Documento de alta para cuenta WebTIS`** (contiene usuario/contraseña de FTP `sullu` y BD `sullu_db`).
- [ ] La **contraseña de administrador** definida para `admin@exacontrol.com`.
- [ ] *(Opcional)* Acceso al repositorio Git por si hiciera falta algún ajuste menor en vivo.

---

## 4. Qué conversar con el encargado del Laboratorio al llegar

Antes de empezar, habla con el responsable de servidores / auxiliar de WebTIS y confírmale estos 4 puntos:

1. **Acceso SSH:**
   - *"Somos del grupo SULLU. Nuestra cuenta en `tis.cs.umss.edu.bo` requiere **Node 20.19.0** para NestJS y Next.js. ¿Nos pueden habilitar o indicar usuario/puerto **SSH** dentro de la red del laboratorio?"*
2. **Gestor de procesos:**
   - *"¿Tienen `pm2` instalado o recomiendan `systemd` / `nohup` para mantener corriendo los procesos Node?"*
3. **Puertos internos libres:**
   - *"¿Podemos usar los puertos internos `3000` (Frontend) y `3001` (Backend), o qué rango de puertos asignan a nuestro grupo?"*
4. **Proxy reverso en Apache:**
   - *"¿Apache permite `RewriteRule ... [P]` en `public_html/.htaccess` (`mod_proxy` y `mod_proxy_http` activos), o ustedes agregan el `ProxyPass` directo en el VirtualHost de `sullu.tis.cs.umss.edu.bo`?"*

> **Regla de seguridad WebTIS:** NUNCA elimines, muevas ni renombres las carpetas `public_html` ni `logs` en la cuenta del servidor.

---

## 5. Paso a paso del despliegue en el servidor

### Paso 1: Subir `deploy_package.zip` al servidor
1. En una PC del laboratorio, abre **FileZilla** (o Total Commander) o entra a `https://sullu.tis.cs.umss.edu.bo/net2ftp`.
2. Conéctate con las credenciales FTP del PDF oficial:
   - **Servidor:** `167.157.26.45` · **Puerto:** `21` · **Usuario:** `sullu` · **Contraseña:** *(la del PDF WebTIS)*
3. Sube `deploy_package.zip` al directorio **raíz de tu cuenta** (`/`), **al mismo nivel que `public_html` y `logs`** (no dentro de `public_html`, para que nadie pueda descargarlo desde Internet).

---

### Paso 2: Conectarse por SSH y descomprimir
En la terminal SSH dentro del laboratorio:

```bash
# Confirmar ubicación actual y que existen public_html y logs (NO tocarlos)
pwd
ls -la

# Crear carpeta de aplicación fuera de public_html y descomprimir
mkdir -p ~/exacontrol
unzip -o ~/deploy_package.zip -d ~/exacontrol
cd ~/exacontrol
ls -la
```

Deberías ver: `Backend/`, `Frontend/`, `database/`, `deploy/`, `ecosystem.config.cjs`, `DEPLOY.md`.

---

### Paso 3: Verificar Node 20.19.0 e instalar dependencias Linux
Verifica la versión de Node disponible (si usan `nvm`, activa la `20.19.0`):

```bash
node -v
# Si no muestra v20.19.x, prueba:
# nvm use 20.19.0   (o consulta al encargado dónde está instalado Node 20.19.0)
```

Verifica si los puertos `3000` y `3001` están libres en el servidor:

```bash
ss -tulpn | grep -E ':3000|:3001' || echo "Puertos 3000 y 3001 libres"
```

*(Si alguno estuviera ocupado por otro grupo, revisa la sección 6 antes de continuar).*

Instala las dependencias de producción (esto compila `bcrypt` para Linux y descarga el motor Prisma para Debian):

```bash
# --- BACKEND ---
cd ~/exacontrol/Backend
cp .env.production .env
mkdir -p uploads/estudiantes
npm ci --omit=dev
npx prisma generate

# --- FRONTEND ---
cd ~/exacontrol/Frontend
cp .env.production .env
npm ci --omit=dev
```

*(Opcional)* Verifica conectividad directa a `sullu_db` desde `Backend/`:

```bash
cd ~/exacontrol/Backend
npx prisma db execute --stdin <<< "SELECT COUNT(*) AS tablas FROM pg_tables WHERE schemaname='public';"
```
Debe devolver `35`.

---

### Paso 4: Levantar Backend y Frontend

#### Opción A: Con PM2 (recomendada si está instalado)
```bash
which pm2
cd ~/exacontrol
pm2 start ecosystem.config.cjs
pm2 save
pm2 status
```

#### Opción B: Sin PM2 (con `nohup`, si no hay PM2 ni `systemd`)
```bash
mkdir -p ~/logs

cd ~/exacontrol/Backend
nohup env NODE_ENV=production PORT=3001 node dist/main.js > ~/logs/exacontrol-backend.log 2>&1 &

cd ~/exacontrol/Frontend
nohup env NODE_ENV=production PORT=3000 ./node_modules/.bin/next start -H 127.0.0.1 -p 3000 > ~/logs/exacontrol-frontend.log 2>&1 &

sleep 3
ps aux | grep -E 'dist/main.js|next start'
```

#### Prueba local dentro del SSH (antes de tocar Apache)
```bash
curl -sS http://127.0.0.1:3001/health
echo ""
curl -I http://127.0.0.1:3000/login
```
- `127.0.0.1:3001/health` debe responder JSON con `"status":"ok"` y `"database":{"status":"up"}`.
- `127.0.0.1:3000/login` debe responder `HTTP/1.1 200 OK`.

Si alguno falla aquí, revisa inmediatamente los logs (`pm2 logs` o `tail -n 80 ~/logs/exacontrol-*.log`) antes de pasar al Paso 5.

---

### Paso 5: Configurar el proxy en Apache

Primero prueba copiando el `.htaccess` preparado (respalda antes cualquier `.htaccess` previo si existiera):

```bash
[ -f ~/public_html/.htaccess ] && cp ~/public_html/.htaccess ~/public_html/.htaccess.bak
cp ~/exacontrol/deploy/public_html.htaccess ~/public_html/.htaccess
```

Haz una prueba rápida en el navegador o con `curl`:
```bash
curl -i https://sullu.tis.cs.umss.edu.bo/backend/health
```

- **Si responde `200 OK`:** ¡Apache proxy quedó funcionando! Pasa al Paso 6.
- **Si responde `500 Internal Server Error`:** Apache no permite el flag `[P]` dentro de `.htaccess` o no tiene habilitados `mod_proxy` / `mod_proxy_http`.
  1. Quita el `.htaccess` de proxy para restaurar Apache:
     ```bash
     rm ~/public_html/.htaccess
     [ -f ~/public_html/.htaccess.bak ] && mv ~/public_html/.htaccess.bak ~/public_html/.htaccess
     ```
  2. Pide al encargado del laboratorio que habilite `a2enmod proxy proxy_http` y agregue este bloque dentro del VirtualHost de `sullu.tis.cs.umss.edu.bo`:
     ```apache
     ProxyPreserveHost On
     ProxyPass /net2ftp !
     ProxyPass /phppgadmin !
     ProxyPass /backend http://127.0.0.1:3001
     ProxyPassReverse /backend http://127.0.0.1:3001
     ProxyPass / http://127.0.0.1:3000/
     ProxyPassReverse / http://127.0.0.1:3000/
     ```
  3. Tras recargar Apache (`systemctl reload apache2`), vuelve a probar `https://sullu.tis.cs.umss.edu.bo/backend/health`.

> **Importante:** Asegúrate también de que `https://sullu.tis.cs.umss.edu.bo/net2ftp` y `https://sullu.tis.cs.umss.edu.bo/phppgadmin` sigan abriendo normalmente y no sean capturados por el proxy hacia Next.js.

---

### Paso 6: Pruebas de verificación obligatorias (en navegador antes de salir del lab)

Abre las DevTools del navegador (`F12` → pestañas **Console** y **Network**) y valida todo en orden:

1. **Healthcheck API:**
   - `https://sullu.tis.cs.umss.edu.bo/backend/health` → `200 OK`, `"database": {"status": "up"}`.
2. **Swagger (si aplica):**
   - `https://sullu.tis.cs.umss.edu.bo/backend/api/docs` → carga documentación de la API.
3. **Login y sesión (NextAuth + JWT):**
   - Entra a `https://sullu.tis.cs.umss.edu.bo/login`.
   - Inicia sesión con `admin@exacontrol.com` y la contraseña definida por el equipo.
   - Verifica que redirige al dashboard sin errores `401` ni `CORS` ni `Mixed Content` en consola.
4. **Operaciones CRUD contra PostgreSQL (`sullu_db`):**
   - Abre **Usuarios**, **Roles** y **Ambientes** → debe listar los datos UMSS sembrados.
   - Crea un registro de prueba (o edita un ambiente) y recarga la página (`F5`) para confirmar persistencia en `sullu_db`.
5. **Subida de foto y reconocimiento facial HU23 (prueba clave):**
   - Verifica en consola/logs del Backend que `@vladmandic/face-api` + `@tensorflow/tfjs-backend-wasm` inicien correctamente al validar o subir una foto de estudiante (se guardará en `~/exacontrol/Backend/uploads/estudiantes/` y debe verse por HTTP en `/backend/uploads/estudiantes/...`).
6. **Cierre limpio:**
   - Elimina `~/deploy_package.zip` si ya descomprimiste todo correctamente, o déjalo fuera de `public_html`.
   - Verifica `pm2 status` (o `ps aux`) para confirmar que los procesos siguen en pie tras cerrar tu sesión SSH.

---

## 6. Guía rápida si algo falla (Troubleshooting)

| Síntoma | Causa probable | Solución |
| --- | --- | --- |
| `Error: listen EADDRINUSE :::3000` o `:::3001` | Otro proyecto en el mismo servidor WebTIS ya usa ese puerto | Elige dos puertos libres (ej. `3100` y `3101`) y cámbialos en `Backend/.env` (`PORT=3101`), `Frontend/.env` (`PORT=3100` y `BACKEND_INTERNAL_URL=http://127.0.0.1:3101`), `ecosystem.config.cjs` (incluyendo `-p 3100` en `args` y `PORT`) y el proxy Apache. |
| `500 Internal Server Error` al copiar `.htaccess` | Apache bloquea `[P]` en `.htaccess` o falta `mod_proxy_http` | Borra `public_html/.htaccess` y pide al encargado agregar las reglas `ProxyPass` en el VirtualHost de Apache. |
| `502 Bad Gateway` en el dominio | Apache intenta hacer proxy pero Node está caído o escuchando en otro puerto | Revisa `curl http://127.0.0.1:3001/health`, `pm2 logs` o `~/logs/exacontrol-*.log`. |
| `invalid ELF header` en `bcrypt` o Prisma | Se copiaron `node_modules` de Windows o no se corrió `npm ci` en Linux | Ejecuta `rm -rf node_modules && npm ci --omit=dev` (y `npx prisma generate` en `Backend`) dentro del servidor Debian. |
| `JWT_SECRET environment variable is required` | No se copió `.env.production` a `.env` antes de arrancar Backend | Ejecuta `cd ~/exacontrol/Backend && cp .env.production .env` y reinicia Backend. |
| Error `Mixed Content` o llamadas a `:3001` en el navegador | Caché vieja o variables del Frontend no apuntan a `/backend` | Limpia caché (`Ctrl+Shift+R`) y verifica que `Frontend/.env` tenga `NEXT_PUBLIC_API_URL=https://sullu.tis.cs.umss.edu.bo/backend`. |
| Login falla con `401` o `CredentialsSignin` | NextAuth (`Frontend`) no alcanza al Backend interno | Revisa `BACKEND_INTERNAL_URL=http://127.0.0.1:3001` y `NEXTAUTH_URL=https://sullu.tis.cs.umss.edu.bo` en `Frontend/.env`, y revisa `pm2 logs exacontrol-frontend`. |

---

## 7. Plan B (si el Laboratorio confirma que NO permiten Node.js en WebTIS)

Si al llegar al laboratorio te confirman que **las cuentas de estudiantes no tienen SSH ni permiso para ejecutar procesos persistentes de Node.js** (solo Apache + PHP 8.2 + archivos estáticos en `public_html/`):

1. No borres `sullu_db` (ya quedó lista en WebTIS).
2. Pregunta al encargado únicamente si la cuenta permite conexiones salientes desde PHP o si el proyecto puede usar backend externo (Render/Railway).
3. Al regresar, elegimos de inmediato entre:
   - **Frontend estático en WebTIS + Backend NestJS en Render/Railway** (mantiene el 100% del backend intacto, incluido el motor facial WASM HU23), o
   - **Migración de API a PHP 8.2 + Frontend estático en `public_html/`** conectado directamente a `sullu_db` (con el motor facial movido a navegador/desactivado y sin el daemon `backup.sh`).
