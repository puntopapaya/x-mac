# Cómo publicar x-mac en GitHub

## La primera vez

1. En GitHub aprieta **+ › New repository**. Nombre: `x-mac`. Marca **Public** y créalo sin README.
2. Aprieta **uploading an existing file** y arrastra `Fuente`, `app.conf`, `construir.command`, `crear_dmg.command`, `README.md`, `PUBLICAR_EN_GITHUB.md` y `.gitignore`.
   - No subas `build`, `dist` ni `x-mac.app`.
3. Entra a **Releases › Create a new release**.
   - Tag: `v1.1`
   - Título: `x-mac 1.1`
   - Adjunta `dist/x-mac.dmg`, con ese nombre exacto.
   - Descripción:

   ```
   x-mac 1.1: corta y mueve archivos en Finder con Cmd + X y Cmd + V.

   Descarga x-mac.dmg, abre el instalador y arrastra la app a Aplicaciones.
   La primera vez macOS te pedirá autorizarla: el instalador trae un PDF con los pasos.

   ¿Te sirvió? Colabora en https://link.mercadopago.cl/puntopapaya
   ```

4. Aprieta **Publish release**. El enlace para compartir queda así:
   `https://github.com/puntopapaya/x-mac/releases/latest/download/x-mac.dmg`

## Cada versión nueva

1. En `app.conf` sube `VERSION` (por ejemplo a `1.2`) y suma uno a `BUILD`.
2. Corre `bash crear_dmg.command`.
3. Sube los archivos que cambiaron y crea un Release con el tag `v1.2` y el .dmg nuevo.

Con eso, las apps instaladas avisan que hay una versión nueva y puntopapaya.com/recursos muestra el .dmg y la novedad. En la descripción del Release cuenta primero qué cambió: ese texto sale en la página.

La app compara el tag con su versión, así que los dos números tienen que coincidir.
