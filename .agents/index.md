# Sanctum Rosarium

App para rezar el Santo Rosario, católica y de código abierto. Qué es y para quién:
`docs/producto.md`.

## Estructura

- `ios/` - iPhone, iPad, widgets y Apple Watch (Swift, SwiftUI). `RosaryKit` es la lógica sin pantallas
- `android/` - Android y su widget (Kotlin, Compose). `core` es la lógica sin pantallas
- `packages/rosary` - el motor: secuencia de pasos, calendario, rotación de evangelios
- `packages/app-model` - las reglas que siguen las dos apps: cola de audio, sesión, diario, ajustes
- `content/` - oraciones, misterios y pasajes, cada uno con su fuente
- `shared/` - lo que llevan las dos apps. `copy/`, `design/`, `fonts/`, `audio/` y `mysteries/` son la
  fuente; `content/` y `vectors/` se generan
- `site/` - sitio en Astro (sanctumrosarium.app), español e inglés; el texto litúrgico sale de `content/`

## Reglas del producto

- **Ningún texto que se reza se escribe de memoria.** Sale de `content/` con su fuente.
- Lo esencial del Rosario (misterio, Padrenuestro, diez Avemarías, Gloria) no se puede
  apagar.
- La app funciona completa sin conexión y sin cuentas: no hay servidor. El diario vive
  solo en el dispositivo; el reloj lo comparte con el teléfono por WatchConnectivity.
- Se cuentan actos (rosarios, decenas, días), y solo las decenas rezadas hasta el final.
  Sin rachas que se pierden, sin comparar con otros, sin promesas de efectos espirituales.
- Nada interrumpe el rezo: ni diálogos, ni permisos, ni avisos.
- Los estilos cambian la apariencia, nunca el texto ni la estructura.

## Código

- Código, comentarios y commits en inglés; documentación y copy en español e inglés.
- El diario guarda la fecha local de quien reza, no UTC.
- Lo que hace una app lo hace la otra, con los controles de cada plataforma.
- Los textos de la interfaz viven en `shared/copy/` y los estilos en `shared/design/`. Lo
  generado no se edita a mano: `pnpm native:generate`.
- Las reglas del rezo se escriben en `packages/` y las dos apps las comprueban contra
  `shared/vectors/`.
- El proyecto de Xcode sale de `ios/project.yml` (`pnpm ios:project`).
- Los datos de las versiones 1.x (`SQLite/journal.db` y el almacén de ajustes) se leen y se
  importan. Un archivo que no se puede leer nunca se reemplaza.

## Comandos

- `pnpm ios` / `pnpm android` - compila y abre en el simulador / emulador, sin llaves
- `pnpm test`, `pnpm typecheck`, `pnpm native:check` - motor, contenido, reglas y generados
- `pnpm ios:test` / `pnpm android:test` - lógica de cada app
- `pnpm ios:test:ui` / `pnpm android:test:ui` - pruebas de pantalla, en simulador o emulador
- `pnpm watch:content` - regenera lo que lleva el reloj
- `pnpm site` / `pnpm site:test` - sitio en desarrollo / compila y prueba contraste, enlaces y metadatos
- `pnpm --filter site og` - regenera las imágenes para redes de `site/public/og`
- `pnpm ios:release` / `pnpm android:release` - paquete de tienda firmado (`docs/publicar.md`)

Las apps de desarrollo abren en cualquier estado con `-demo` (iOS) o `--es demo` (Android):
`DemoLaunch` en cada proyecto dice qué acepta.
