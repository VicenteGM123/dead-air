# Don't Wake the Dragon

Roguelike de físicas en primera persona. Eres un enano que entra a la guarida de un dragón dormido, roba tesoros
**con las manos** (dos manos físicas independientes), los lleva cargando hasta la mazmorra y los vende. Para escapar
hay que quitarle al dragón la llave que tiene sobre la garra y abrir con ella el candado de la reja. Si el dragón
despierta, pierdes todo lo de la partida y vuelves a empezar.

Godot 4.7 con física Jolt. Los modelos (la gran sala enana, el dragón, los tesoros, los guanteletes y los objetos
hundidos en el oro) salen de scripts de Python para Blender que exportan GLB; las texturas, también. Los sonidos se
sintetizan al arrancar y cada partida reparte los tesoros con una semilla. El juego está en inglés, español y chino
simplificado; esta documentación, en español.

**Estado: prototipo de la fase 1** (las manos, la física, el ruido y el dragón) **con el arte de la bóveda**: una sala
enana colosal inundada de oro, con el dragón dormido sobre una montaña de monedas, y la llave para escapar. Sin tienda,
mejoras ni menús todavía. Diseño técnico y decisiones en [`docs/DESIGN.md`](docs/DESIGN.md).

## Cómo jugar

**En el navegador:** <https://vicentegm123.github.io/dead-air/dragon/web/> (unos 50 MB la primera vez; Chrome, Edge o
Firefox de escritorio con aceleración gráfica). Haz clic en la ventana para empezar. En el navegador Godot usa el
renderizador Compatibility (WebGL 2): sin niebla volumétrica ni oclusión ambiental, y solo el haz de luz proyecta
sombras. Para que vaya fluido, en el navegador dibuja a la resolución de la página (no a la de la pantalla en
pantallas de alta densidad), sin antialiasing MSAA, con las partículas en la CPU y como mucho 4 pasos de física por
fotograma.

**En Godot:**

1. Instala [Godot 4.7](https://godotengine.org/download) (probado con 4.7.2, la versión estándar, no la .NET).
2. Abre `dragon/game/project.godot` y pulsa F5.
3. Haz clic en la ventana para capturar el ratón. Esc la suelta (pausa).

La primera vez Godot importa el proyecto (unos segundos; los modelos ya vienen hechos en `game/assets/models/`). Al empezar cada partida la pantalla se queda en negro un
segundo y medio mientras las pilas de tesoros se asientan.

## Controles

| Acción | Control |
|---|---|
| Mano izquierda / derecha | **mantener** botón izquierdo / derecho del ratón (soltar el botón = soltar) |
| Acercar / alejar lo que sostienes | rueda del ratón |
| Girar lo que sostienes | mantener R y mover el ratón |
| Moverse | W A S D |
| Mirar | ratón |
| Agacharse (más lento y más silencioso) | Ctrl o C |
| Ayudas en pantalla | F1 |
| Idioma (inglés, español, chino) | F2 |
| Panel de depuración (alerta del dragón, ruidos, manos) | F3 |
| Pausa | Esc |

### Las dos manos

- La mano que pulsaste **la última** es la activa: lo que sostiene sigue a la vista. Mira arriba para levantar.
- **Pulsar la otra mano aparca la primera**: se queda quieta donde estaba aunque mires a otro lado. Si al pulsar no
  había nada bajo la mira, la mano sigue buscando mientras mantienes el botón y agarra aquello en lo que **detengas**
  la mira (pasarla por encima de una pila no agarra nada). Así se sostiene una cosa y se trabaja con otra: levantar
  una punta de un cofre, pulsar la otra mano, mirar lo que había debajo y sacarlo; sujetar una pila mientras tiras de
  una pieza…
- **Las dos manos en el mismo objeto** lo cargan juntas (separadas, no en el mismo punto): así se levanta el cofre o
  se lleva una bandeja llena de monedas sin que se caigan. Para poner la segunda mano en lo que ya sostiene la
  primera, deja la mira quieta un instante sobre el otro extremo.
- Lo pesado se retrasa, se balancea y cansa: si tiras demasiado o lo empujas contra algo, **se te resbala**.

### El dragón

No hay barra en pantalla: escúchalo y míralo. Dormido ronca y le sale humo por la nariz al respirar. Inquieto, mueve
la cola, resopla y se le enciende un brillo de brasas entre las escamas. Medio despierto, levanta la cabeza hacia el
último ruido, entreabre los ojos y gruñe. Si ruge, se acabó. Se calma solo si dejas de hacer ruido unos
segundos. Lo que más le molesta son los golpes seguidos (una pila que se derrumba), las cosas pesadas que caen, lo que
se rompe, pisar montones de monedas y tocarlo. Su oído no cambia con lo que llevas ganado.

Para vender, lleva el tesoro hasta el **cajón de madera de la mazmorra**, suéltalo dentro y déjalo quieto un momento.

### La llave y la reja

La reja de la mazmorra está cerrada con una cadena y un **candado**. La llave está **sobre la garra derecha del dragón**,
en la montaña de oro, bajo el haz de luz: brilla, destella y de ella sube una columna de luz dorada, así que se ve desde
toda la sala. Quitársela es lo más arriesgado del juego: hay que subir por el oro (los pasos suenan) y levantarla sin
arrastrarla, porque rozar al dragón es lo más ruidoso que hay. Lleva la llave hasta el candado y tócalo con ella: se
abre, la reja gira y entra la luz de fuera. Sal por la reja y **escapas** con todo el oro que hayas vendido. El cajón no
compra la llave.

## Pruebas y depuración

Argumentos de depuración (después de `--`, o en el navegador en la dirección, como `?seed=3&at=vault&debug=1`):
`seed=N` (misma guarida cada vez), `debug=1` (panel F3 abierto), `at=vault|dragon|key|gate` (empezar en la bóveda, junto
al dragón, frente a la llave o frente a la reja).

```sh
cd dragon/game
godot --path . -- seed=42 debug=1
```

Pruebas automáticas sin ventana: un bot maneja los controles (aparca manos, levanta una punta del cofre con una mano y
saca con la otra la corona atrapada debajo sin despertar al dragón, levanta el cofre con dos manos, lleva una bandeja
con monedas, vende una copa, despierta al dragón…) y mide lo que hace la física. Ver la tabla en
[`docs/DESIGN.md`](docs/DESIGN.md#8-pruebas).

```sh
cd dragon/game
GODOT=/ruta/a/godot tools/run_tests.sh            # todas
GODOT=/ruta/a/godot tools/run_tests.sh hold park  # algunas
```

Capturas desde puntos fijos (necesita GPU o un driver por software; en Linux sin pantalla, `xvfb-run`). `only=`
elige vistas (`vault_reveal`, `causeway`, `dragon_front`, `overview`… ver `tools/shots.gd`):

```sh
godot --path . --resolution 1280x720 -- seed=1 shots=/ruta/absoluta/capturas only=vault_reveal,dragon_front
```

## Arte (Blender por código)

Todo el arte está en `dragon/blender/`, como scripts que se pueden leer y cambiar. Se ejecutan con Blender 4.2+ o con
el módulo `bpy` de Python (probado con `bpy` 5.0):

```sh
cd dragon/blender
blender --background --python build_arch.py     # o: python build_arch.py (con pip install bpy)
```

| Script | Escribe | Qué es |
|---|---|---|
| `gen_textures.py` | `game/assets/textures/*.png` | ruido, relieve y celdas para los shaders (piedra, oro, escamas); sin texto. Solo necesita Python y numpy |
| `build_arch.py` | `game/assets/models/arch.glb` | piezas de la sala enana: columnas de roble, techo artesonado, arcos, muros con relieves, escaleras, braseros, estatuas de reyes, la gran puerta de roble |
| `build_dragon.py` | `game/assets/models/dragon.glb`, `dragon.json` | el dragón con su esqueleto (columna, cuello, cola, patas, alas) y pesos; el `.json` trae sus colisiones, ojos, fosas nasales y el lecho que deja en el oro |
| `build_props.py` | `game/assets/models/props.glb` | guanteletes y antebrazos del enano, la forma visible de cada tesoro (y la llave), los objetos hundidos en el oro, el candado y la cadena de la reja, estandartes, candelabros, cerchas, barriles, cajas, vagoneta y escalera |
| `lib.py` | | utilidades comunes (construir mallas, materiales por nombre, exportar) |

Los materiales de los GLB solo llevan un nombre: el juego los cambia por los suyos (`scripts/world/mat_lib.gd` y los
shaders de `game/assets/shaders/`). Después de regenerar un GLB, Godot lo reimporta solo al abrir el proyecto (o con
`godot --headless --path game --import`).

Para mirar las piezas sueltas con la luz del juego:

```sh
cd dragon/game
godot --path . res://tools/preview.tscn -- kit=arch out=/ruta/absoluta/vistas      # cada pieza de arch.glb
godot --path . res://tools/preview.tscn -- hands=1 out=/ruta/absoluta/vistas       # las manos en primera persona
```

## Versión web

`sh dragon/tools/export_web.sh` exporta con el preset "Web" de `game/export_presets.cfg` (Compatibility / WebGL 2,
sin hilos, para que funcione en GitHub Pages) a `dragon/web/`, y arregla el audio web de Godot 4.7 en `index.js` (como
`caldero/tools/export_web.sh`). Necesita Godot 4.7.2 con las plantillas de exportación web instaladas
(`GODOT=/ruta/a/godot`). El preset incluye `*.json` (lo usa el dragón) y deja fuera `tools/`.

## Estructura

```
dragon/
  docs/DESIGN.md        diseño técnico, decisiones tomadas y pendientes
  blender/              scripts de Blender que hacen los modelos y las texturas
  game/
    project.godot
    main.tscn           arma la partida (scripts/main.gd)
    assets/models/      GLB generados (sala, dragón, objetos) y dragon.json
    assets/shaders/     piedra, mar de monedas, escamas, ojos, cuernos, alas, haz de luz, brasas
    assets/textures/    texturas de ruido generadas
    scripts/core/       partida, bus de ruido, capas
    scripts/player/     cuerpo del enano y cámara
    scripts/hands/      manos, controlador de agarre, física del agarre
    scripts/props/      tesoros (datos, cuerpo rígido, mallas)
    scripts/dragon/     oído, estados, modelo y animación del dragón
    scripts/world/      nivel, mar de oro, pilas de cada partida, cajón de venta, materiales, efectos
    scripts/audio/      sonidos sintetizados provisionales
    scripts/ui/         interfaz mínima y panel de depuración
    data/               tesoros, materiales, manos y dragón (.tres, editables)
    i18n/strings.csv    textos en inglés, español y chino simplificado
    tools/              bots de prueba, capturas y visor de piezas
  tools/export_web.sh   exporta la versión web
  web/                  la versión web exportada (se publica en GitHub Pages)
```
