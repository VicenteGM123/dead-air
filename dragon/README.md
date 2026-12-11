# Don't Wake the Dragon

Roguelike de físicas en primera persona. Eres un enano que entra a la guarida de un dragón dormido, roba tesoros
**con las manos** (dos manos físicas independientes), los lleva cargando hasta la mazmorra y los vende. Si el dragón
despierta, pierdes todo lo de la partida y vuelves a empezar.

Godot 4.7, todo generado por código (mallas, sonidos y nivel), física Jolt. El juego está en inglés, español y chino
simplificado; esta documentación, en español.

**Estado: prototipo de la fase 1** (las manos, la física, el ruido y el dragón). Sin tienda, mejoras, llave, menús ni
assets finales todavía. Diseño técnico y decisiones en [`docs/DESIGN.md`](docs/DESIGN.md).

## Cómo jugar

1. Instala [Godot 4.7](https://godotengine.org/download) (probado con 4.7.2, la versión estándar, no la .NET).
2. Abre `dragon/game/project.godot` y pulsa F5.
3. Haz clic en la ventana para capturar el ratón. Esc la suelta (pausa).

La primera vez Godot importa el proyecto (unos segundos). Al empezar cada partida la pantalla se queda en negro un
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

No hay barra en pantalla: escúchalo y míralo. Dormido ronca. Inquieto, mueve la cola y resopla. Medio despierto,
levanta la cabeza hacia el último ruido y gruñe. Si ruge, se acabó. Se calma solo si dejas de hacer ruido unos
segundos. Lo que más le molesta son los golpes seguidos (una pila que se derrumba), las cosas pesadas que caen, lo que
se rompe, pisar montones de monedas y tocarlo. Su oído no cambia con lo que llevas ganado.

Para vender, lleva el tesoro hasta el **cajón de madera de la mazmorra**, suéltalo dentro y déjalo quieto un momento.

## Pruebas y depuración

Argumentos de depuración (después de `--`): `seed=N` (misma guarida cada vez), `debug=1` (panel F3 abierto).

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

Capturas desde puntos fijos (necesita GPU o un driver por software; en Linux sin pantalla, `xvfb-run`):

```sh
godot --path . --resolution 1280x720 -- seed=1 shots=/ruta/absoluta/capturas
```

## Estructura

```
dragon/
  docs/DESIGN.md        diseño técnico, decisiones tomadas y pendientes
  game/
    project.godot
    main.tscn           arma la partida (scripts/main.gd)
    scripts/core/       partida, bus de ruido, capas
    scripts/player/     cuerpo del enano y cámara
    scripts/hands/      manos, controlador de agarre, física del agarre
    scripts/props/      tesoros (datos, cuerpo rígido, mallas)
    scripts/dragon/     oído, estados, modelo y animación del dragón
    scripts/world/      nivel, pilas de cada partida, cajón de venta
    scripts/audio/      sonidos sintetizados provisionales
    scripts/ui/         interfaz mínima y panel de depuración
    data/               tesoros, materiales, manos y dragón (.tres, editables)
    i18n/strings.csv    textos en inglés, español y chino simplificado
    tools/              bots de prueba y capturas
```
