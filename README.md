# Recepción de mercadería · TI3062

Proyecto individual de Sebastián Madrid, INACAP La Serena, lista 13. Un local registra entradas de productos y consulta las últimas recepciones. El sistema de gestión conserva la planificación, los controles, las pruebas y el informe generado desde los datos.

- Sistema de gestión publicado en https://ti3062-13-eg5.pages.dev
- Repositorio público en https://github.com/IINova1/ti3062-13
- Datos del proyecto en `data/proyecto-13.json`

## Infraestructura

La VPC `10.13.0.0/16` tiene dos subredes en `us-east-1a`. La pública `10.13.1.0/24` aloja el servidor web y bastión. La privada `10.13.2.0/24` aloja PostgreSQL. El grupo de la base acepta conexiones en 5432 y 22 exclusivamente desde el grupo web.

## Uso del gestor

Desde la raíz, ejecuta `python -m http.server 8013 --bind 127.0.0.1` y abre http://127.0.0.1:8013. Los datos se cargan desde el JSON del repositorio la primera vez. Las ediciones se guardan en ese navegador. Exporta el JSON para trasladar el proyecto con sus evidencias. El botón de PDF abre la impresión del documento actualizado. Selecciona «Guardar como PDF».

En Cloudflare Pages publica únicamente los archivos del gestor y su carpeta de datos. La aplicación de recepción requiere PHP y PostgreSQL y se despliega por separado en AWS.

