# Publicar

Los paquetes de tienda se compilan y firman en una Mac. Los comandos no suben nada: dejan el
archivo listo y revisado.

```sh
pnpm ios:release 2.0.0 100
pnpm android:release 2.0.0 100
```

El primer valor es la versión y el segundo el número de build. Cada paquete terminado deja una
etiqueta de git (`ios/2.0.0-100`), y el siguiente debe llevar un número mayor. Al subirlo a la
tienda, sube también la etiqueta con `git push origin <etiqueta>`. Los dos comandos
leen las etiquetas del servidor, exigen que no haya cambios sin guardar en git y se detienen si el paquete trae otra versión, el modo de demostración o una firma equivocada.

## Llaves

Viven fuera del repo, en archivos de variables de shell. Ninguna se sube a git.

### Android

`~/.config/aikit/sanctumrosarium-signing.env`, u otro archivo indicado en `ROSARIUM_SIGNING`:

| Variable                   | Qué es                                  |
| -------------------------- | --------------------------------------- |
| `ROSARIUM_UPLOAD_STORE`    | Ruta del almacén con la clave de subida |
| `ROSARIUM_UPLOAD_KEY`      | Nombre de la clave dentro del almacén   |
| `ROSARIUM_UPLOAD_PASSWORD` | Contraseña del almacén y de la clave    |

Google Play firma lo que la gente descarga; la clave de subida solo prueba quién lo envía. Si
se pierde o cambia, se pide el cambio en Play Console, en la firma de la app, con el
certificado de la clave nueva.

### iPhone y Apple Watch

`~/.config/aikit/app-stores.env`, u otro archivo indicado en `APP_STORE_CONNECT`:

| Variable        | Qué es                                                   |
| --------------- | -------------------------------------------------------- |
| `ASC_KEY_ID`    | Identificador de la llave de equipo de App Store Connect |
| `ASC_ISSUER_ID` | Identificador del emisor                                 |
| `ASC_KEY_PATH`  | Ruta del archivo `.p8`                                   |

Xcode crea con esa llave los certificados y perfiles que falten. Lo que no puede hacer es
asignar el grupo `group.app.sanctamaria`, que comparten la app, el reloj y sus widgets: cada
identificador debe tenerlo asignado en el portal de Apple Developer.

## Qué deja cada comando

- iOS: `ios/build/release/<versión>-<build>/app.ipa`, con el archivo de Xcode y sus símbolos al lado.
- Android: `android/app/build/outputs/bundle/release/app-release.aab`.

## Fichas de las tiendas

Los textos y las imágenes viven en `store/`, por tienda e idioma. Las imágenes se rehacen con
la app de depuración instalada en un simulador o emulador:

```sh
pnpm store:captures iphone "<simulador>"   # también ipad, watch, android y tablet
pnpm store:frames --preview                # y con --ipad, --android o --tablet
pnpm store:creatives search
```

- El reloj se captura con su iPhone encendido. Sus dos capturas, `watch-beads` y `watch-text`,
  van sin marco en `APP_WATCH_SERIES_10`. El simulador puede dejar a la vista la marca de la
  corona sobre el nombre del misterio: en ese caso se repite la captura.
- `--preview` deja en `store/preview/` una hoja con toda la serie para revisarla de un vistazo.
