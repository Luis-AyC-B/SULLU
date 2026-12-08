# Guía de Despliegue — EXACONTROL (SULLU) en WebTIS

## Estado del despliegue ejecutado

- **Hosting:** WebTIS UMSS (`https://sullu.tis.cs.umss.edu.bo`)
- **Base de datos PostgreSQL:** `sullu_db` en `localhost:5432` (**PostgreSQL 15.19**, ya inicializada y verificada con **35 tablas**, triggers/funciones de auditoría HU21 y datos iniciales UMSS).
- **Usuario administrador inicial:** `admin@exacontrol.com` (contraseña actualizada y almacenada con hash `bcrypt` en `sullu_db`).
- **Paquete listo para servidor:** `deploy_package.zip` en la raíz del repositorio (`C:\sullu\SULLU\deploy_package.zip`).

> [!IMPORTANT]
> Desde red externa al campus, el puerto SSH (`22`) no está abierto y FTP directo (`167.157.26.45:21`) bloquea el canal de datos PASV. La inicialización de `sullu_db` se realizó vía HTTPS (`net2ftp` + `install_db.php` temporal, ya eliminado del servidor). Para iniciar los procesos **Node 20.19.0** y habilitar el proxy reverso en Apache se requiere ejecutar los pasos finales desde la red de laboratorios o con soporte del Laboratorio de Cómputo.

---

## Cambios realizados para producción

1. **Esquema e inicialización de BD ([database/schema_postgres.sql](database/schema_postgres.sql)):**
   - Consolidación idempotente de las 20 migraciones Prisma (`schema.prisma`), tabla `archivo_registros_hu21`, índice parcial `examenes_reserva_activa_key`, tabla `_prisma_migrations` y triggers/funciones de auditoría HU21.
   - Datos iniciales idempotentes: 15 módulos, 40 permisos, 5 roles base, usuario administrador (`admin@exacontrol.com`), 9 docentes UMSS, 10 horarios fijos, 4 tipos de aula, 5 facultades, 15 carreras, 81 materias y 20 ambientes.
2. **Backend NestJS ([Backend/](Backend/)):**
   - Nuevo cargador de entorno [Backend/src/load-env.ts](Backend/src/load-env.ts) importado al inicio de [Backend/src/main.ts](Backend/src/main.ts) para cargar `.env.production` / `.env` automáticamente sin depender del CLI de Prisma.
   - CORS actualizado en `Backend/src/main.ts` para `https://sullu.tis.cs.umss.edu.bo` y `http://sullu.tis.cs.umss.edu.bo`, y creación automática de `uploads/estudiantes`.
   - Fallback local en [Backend/src/portal-estudiante/supabase-storage.ts](Backend/src/portal-estudiante/supabase-storage.ts): si no se configuran credenciales de Supabase, las fotos se almacenan en `./uploads/estudiantes` y se sirven en `/uploads/estudiantes/...`.
   - Archivos `.env.example` (versionable) y `.env.production` (ignorado por Git).
3. **Frontend Next.js ([Frontend/](Frontend/)):**
   - Corrección en [Frontend/src/app/validar-qr/page.tsx](Frontend/src/app/validar-qr/page.tsx) para priorizar `NEXT_PUBLIC_API_URL` en producción sobre el fallback `:3001` HTTP.
   - Soporte de `BACKEND_INTERNAL_URL` en [Frontend/src/shared/lib/auth.ts](Frontend/src/shared/lib/auth.ts) para que NextAuth autentique contra `http://127.0.0.1:3001` dentro del servidor sin problemas de SSL/hairpinning.
   - Compilación de producción generada con `NEXT_PUBLIC_API_URL=https://sullu.tis.cs.umss.edu.bo/backend`.
4. **Orquestación y Apache:**
   - [ecosystem.config.cjs](ecosystem.config.cjs) para PM2 (`exacontrol-backend` en puerto `3001` y `exacontrol-frontend` en `3000`).
   - [deploy/public_html.htaccess](deploy/public_html.htaccess) para proteger archivos sensibles y enrutar `/backend/*` → `127.0.0.1:3001` y `/*` → `127.0.0.1:3000` (excluyendo `/net2ftp` y `/phppgadmin`).

---

## Pasos pendientes en servidor (Laboratorio / Soporte WebTIS)

Como no hay acceso SSH desde fuera ni permisos para iniciar servicios Node.js vía `net2ftp`:

1. **Subir y descomprimir `deploy_package.zip`** en el directorio raíz de la cuenta (`~/exacontrol/`, **fuera** de `public_html/`, sin borrar `public_html` ni `logs`).
2. **Instalar dependencias nativas Linux (Node 20.19.0) y generar Prisma Client:**
   ```bash
   cd ~/exacontrol/Backend
   cp .env.production .env
   npm ci --omit=dev
   npx prisma generate

   cd ../Frontend
   cp .env.production .env
   npm ci --omit=dev
   ```
3. **Iniciar Backend + Frontend con Node 20.19.0 (PM2 o systemd):**
   ```bash
   cd ~/exacontrol
   pm2 start ecosystem.config.cjs
   pm2 save
   ```
4. **Configurar proxy Apache en `public_html/.htaccess`** (requiere que Apache tenga habilitados `mod_proxy` y `mod_proxy_http`, o solicitar al Laboratorio de Cómputo el `ProxyPass` del VirtualHost):
   - Copiar `deploy/public_html.htaccess` a `public_html/.htaccess` (conservando acceso a `/net2ftp` y `/phppgadmin`).

---

## Cómo repetir el despliegue en el futuro

1. En tu PC local, compila ambos proyectos:
   ```powershell
   cd Backend
   npx prisma generate
   npm run build

   cd ..\Frontend
   $env:NEXT_PUBLIC_API_URL='https://sullu.tis.cs.umss.edu.bo/backend'
   $env:NEXT_PUBLIC_BACKEND_URL='https://sullu.tis.cs.umss.edu.bo/backend'
   npm run build
   ```
2. Si hubo cambios de esquema en `Backend/prisma/schema.prisma`, regenera `database/schema_postgres.sql` y aplícalo vía `phppgadmin` o `psql -h localhost -U sullu -d sullu_db -f database/schema_postgres.sql`.
3. Sube `Backend/dist`, `Backend/prisma`, `Frontend/.next`, `Frontend/public` (o regenera `deploy_package.zip`) y reinicia en el servidor:
   ```bash
   pm2 reload ecosystem.config.cjs
   ```
4. Verifica:
   - `https://sullu.tis.cs.umss.edu.bo/backend/health` → debe responder HTTP 200 con `database: up`.
   - `https://sullu.tis.cs.umss.edu.bo/login` → iniciar sesión con `admin@exacontrol.com`.
