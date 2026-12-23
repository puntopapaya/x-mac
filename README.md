# x-mac

**App gratuita para cortar y mover archivos en Finder con ⌘X y ⌘V**, hecha en Chile por [Punto Papaya](https://www.puntopapaya.com).

- **⌘X** corta los archivos seleccionados en Finder y **⌘V** los mueve a la carpeta abierta.
- Al renombrar o buscar, el atajo sigue funcionando con el texto.
- Se abre sola al iniciar sesión y vive en la barra de menú. El ícono se puede ocultar.
- No guarda lo que escribes. Solo se conecta a GitHub para buscar versiones nuevas.

## Descargar

**[Descargar x-mac.dmg](../../releases/latest/download/x-mac.dmg)**

Para macOS 13 o posterior, con chip Apple o Intel. Necesita el permiso de **Accesibilidad** para detectar el atajo.

## Abrirla la primera vez

1. Arrastra x-mac a **Aplicaciones** y ábrela. En el aviso, aprieta **Listo**.
2. Ve a **Configuración del Sistema › Privacidad y seguridad**, baja hasta **Seguridad** y aprieta **Abrir igualmente**.

## Colaborar

Es gratis. Si te sirvió, puedes apoyar a Punto Papaya en **[link.mercadopago.cl/puntopapaya](https://link.mercadopago.cl/puntopapaya)**.

## Construirla desde el código

Necesitas las Command Line Tools de Apple (`xcode-select --install`).

```bash
bash crear_dmg.command   # crea dist/x-mac.dmg
```

Se entrega tal cual, sin garantías.
