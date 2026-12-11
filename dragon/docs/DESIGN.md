# Don't Wake the Dragon: diseño técnico del prototipo (fase 1)

Documento de trabajo. Dice qué está construido, cómo funciona por dentro y qué está decidido, qué es solo un ejemplo
y qué falta decidir. Los títulos de sección llevan entre paréntesis el nombre en inglés con el que los cita el código.

## 1. Estado

**Fase 1 (prototipo de físicas): hecha.** Se puede jugar de punta a punta: entrar a la guarida, desarmar pilas con dos
manos físicas, llevar tesoros a la mazmorra, venderlos, despertar al dragón, perder y reiniciar.

**Arte de la bóveda: hecho** (sección 10). Una sala enana colosal inundada de monedas, el dragón con esqueleto sobre
una montaña de oro, tesoros y guanteletes modelados, luz de braseros y un haz frío sobre el dragón.

**La llave y la huida: hechas** (sección 6). La llave está sobre la garra del dragón y abre el candado de la reja;
cruzar la reja gana la partida.

Lo que no está, a propósito (fases siguientes): tienda, mejoras, menús, guardado, animaciones del enano y generación
procedural avanzada.

## 2. Arquitectura

Godot 4.7, GDScript tipado, física **Jolt** (la que trae Godot 4.4+), 60 Hz con interpolación. Los modelos salen de
scripts de Blender (`dragon/blender/`, sección 10) y llegan como GLB; los sonidos se sintetizan al arrancar y la
distribución de cada partida se hace en el juego. No hay plugins.

| Módulo | Archivo | Qué hace |
|---|---|---|
| Partida | `scripts/core/run_state.gd` (autoload `Run`) | semilla, dinero, fase (asentando / jugando / perdida), perder y reiniciar |
| Bus de ruido | `scripts/core/noise_bus.gd` (autoload `NoiseBus`), `noise_event.gd` | recibe eventos de ruido y los reparte una vez por tick de física |
| Capas | `scripts/core/layers.gd` | capas de colisión con nombre |
| Jugador | `scripts/player/player.gd` | cuerpo cápsula, caminar, agacharse, pasos (ruido según el suelo), empujar cosas |
| Cámara | `scripts/player/player_camera.gd` | vista en primera persona, guiñada y cabeceo separados |
| Manos | `scripts/hands/hand.gd`, `hand_model.gd` | estado de cada mano y su modelo |
| Sistema de agarre | `scripts/hands/hands_controller.gd` | entrada → objetivos de cada mano, agarrar / soltar / aparcar / resbalar |
| Física del agarre | `scripts/hands/grab_solver.gd` | fuerzas y pares limitados sobre lo que se sostiene |
| Configuración de manos | `scripts/hands/hand_config.gd`, `data/hands/dwarf_hands.tres` | fuerza, muñeca, alcance… (las mejoras futuras tocarán esto) |
| Tesoros | `scripts/props/treasure_data.gd`, `treasure.gd`, `treasure_factory.gd`, `data/treasures/*.tres` | datos, cuerpo rígido con detección de impactos, mallas y colisiones |
| Materiales | `scripts/props/surface_material.gd`, `data/materials/*.tres` | familia de sonido, sonoridad de golpe / roce / pasos, fricción, rebote, color |
| Dragón | `scripts/dragon/dragon.gd`, `dragon_model.gd`, `dragon_config.gd`, `data/dragon/dragon.tres` | oído, alerta, estados, voz; el modelo con esqueleto y sus poses (respirar, cola, cabeza, ojos, brasas, humo) |
| Nivel | `scripts/world/level.gd` | mazmorra, pasillo y la gran sala con sus colisiones, luces, objetos hundidos en el oro (MultiMesh) |
| Mar de oro | `scripts/world/gold_sea.gd` | las monedas que llenan la sala: altura, dunas, el lecho del dragón y su colisión (mapa de alturas) |
| Arte | `scripts/world/kit.gd`, `mat_lib.gd`, `fx.gd`, `assets/shaders/` | piezas de los GLB, materiales por nombre, fuego, humo, polvo y haces de luz |
| Distribución | `scripts/world/lair_layout.gd` | pilas de tesoros de cada partida según la semilla |
| Venta | `scripts/world/sale_zone.gd` | cajón de venta provisional |
| Audio | `scripts/audio/audio_bank.gd`, `sfx.gd` (autoload `Sfx`) | sonidos provisionales sintetizados al arrancar, reserva de voces 3D |
| Interfaz | `scripts/ui/hud.gd` | dinero, marcadores de manos, nombre y valor de lo apuntado, ayudas, pantalla de derrota, panel de depuración |
| Arranque | `scripts/main.gd`, `main.tscn` | arma la partida |
| Pruebas | `tools/test_runner.gd`, `tools/run_tests.sh`, `tools/shots.gd` | bots de prueba sin ventana y capturas |

Los módulos se hablan con señales (`Run.money_changed`, `Run.run_lost`, `NoiseBus.noise`, `Dragon.state_changed`,
`Dragon.heard`, `HandsController.grabbed / released`) y con recursos (`TreasureData`, `SurfaceMaterial`,
`HandConfig`, `DragonConfig`). Añadir un tesoro es crear un `.tres` en `data/treasures/`.

## 3. Las manos (Two hands with one mouse)

### Controles (provisionales)

| Acción | Control |
|---|---|
| Mano izquierda / derecha | mantener botón izquierdo / derecho del ratón; soltar el botón = soltar |
| Más cerca / más lejos | rueda del ratón |
| Girar lo que sostienes | mantener R y mover el ratón (la vista se queda quieta) |
| Moverse, mirar, agacharse | WASD, ratón, Ctrl (o C) |
| Ayudas / idioma / depuración | F1 / F2 / F3 |

### Un ratón para dos manos

El problema: con un solo ratón hay que poder sostener una cosa y trabajar con otra. La solución del prototipo:

- **La mano que pulsaste la última es la activa**: lo que sostiene sigue a la vista (mirar arriba = levantar). La
  posición del agarre se guarda en el espacio de la cámara; la orientación, solo respecto a la guiñada, así un objeto
  no se inclina al mirar arriba o abajo.
- **Pulsar la otra mano aparca la primera**: sostiene el objeto donde **está** en ese momento (fijo respecto a los pies
  del enano), aunque mires a otro lado. Si la mano tiraba hacia un punto al que no llegaba (levantando una punta de un
  cofre), se queda con el objeto donde llegó, no con aquel punto, para no resbalar enseguida. Si giras más de 70°, el
  brazo no da para más y se viene contigo.
- **Mientras mantienes el botón, la mano busca**: si no había nada bajo la mira al pulsar, agarra aquello en lo que se
  **detenga** la mira (0,1 s girando la vista a menos de 1,6 rad/s). Pasar la mira por encima de una pila no agarra
  nada. Así se aparca una mano y se agarra otra cosa en un solo gesto: pulsar el otro botón, girar hacia el objeto y
  detenerse en él.
- **Las dos manos en el mismo objeto** (separadas al menos 14 cm) forman un agarre a dos manos: el objeto sigue a la
  vista y lo cargan las dos. Más cerca que eso, la segunda mano sigue buscando (por eso se puede pulsar la otra mano
  mirando lo que ya sostienes sin que las dos acaben en el mismo punto). Buscando, la segunda mano solo agarra lo que
  sostiene la primera si la mira se queda casi quieta sobre ello un tercio de segundo: al pasar por encima del cofre
  que sostienes para llegar a lo que hay debajo, no lo agarra por error (convertirlo en un agarre a dos manos haría que
  siguiera a la vista y se moviera).
- **Soltar una mano le devuelve la vista a la otra** sin saltos: sigue desde donde está.

Ejemplos que salen solos: sostener la tapa o el borde de un cofre con una mano y sacar algo de debajo con la otra;
sujetar una pila con una mano mientras se tira de una pieza; llevar una bandeja con las dos manos; agarrar una espada por
el puño (se cae la hoja, por el centro de masa) o con una mano en el puño y otra en la hoja.

### Física (grab_solver.gd)

Nada se teletransporta a la mano, nada se vuelve cinemático y lo que se sostiene no pierde sus colisiones (solo deja de
chocar con la cápsula del propio enano mientras lo sostiene, para no subirse encima de lo que carga).

Cada mano son dos restricciones blandas sobre el cuerpo, resueltas a nivel de velocidad antes de cada paso de física:

1. **Punto**: el punto agarrado del objeto (fijo en el objeto) quiere ir hacia el objetivo de la mano con velocidad
   `(objetivo − punto) / response_time`, limitada, más la velocidad del propio objetivo. El impulso se calcula con la
   matriz de masa efectiva en ese punto, `K = (1/m)·I − [r]×·I⁻¹·[r]×`, así que agarrar lejos del centro de masa hace
   girar y balancearse al objeto de forma natural.
2. **Muñeca**: la orientación del objeto quiere ir hacia la de la mano.

El impulso total de cada restricción está limitado: el punto por la **fuerza** de la mano (130 N, y nunca más de
`masa × 30 m/s²`), la muñeca por su **par** (7 N·m). Ese límite es el peso: lo liviano sigue a la mano al instante, lo
pesado se retrasa, cuelga y se balancea, y lo muy pesado necesita las dos manos (el cofre de 18 kg pesa 176 N: una mano
no lo levanta, pero sí lo inclina por un borde casi 40°; dos manos sí lo levantan). Las dos manos sobre un mismo cuerpo se
resuelven juntas (impulsos secuenciales, 4 iteraciones), así se reparten la carga en vez de pelearse.

- **Al límite, la mano tira hacia donde quiere ir.** El impulso exacto de cuerpo libre (`K⁻¹·Δv`) apunta a otro
  lado cuando el agarre está lejos del centro de masa; limitado, empujaba el cofre de lado y lo sacaba de su apoyo en
  vez de inclinarlo. Una mano saturada tira en la dirección del cambio de velocidad que busca y, si es sobre todo
  levantar, casi en vertical.
- **Una mano sola que no puede ganar cede** (después de 0,2 s seguidos al límite de su fuerza o de su muñeca, para que
  un giro rápido de la vista no cuente): la orientación sostenida sigue al objeto (una espada agarrada por la punta se
  inclina; la muñeca no pelea contra el cofre que se inclina o se baja) y, si el objeto se apoya en algo, el brazo
  también lo sigue de lado. Sigue tirando en vertical (lo demasiado pesado sigue resbalando) y arrastrar sigue
  funcionando, porque un objeto pesado satura la mano con un hueco de uno o dos centímetros.
- **De lado, un brazo es blando**: una mano sola sobre algo pesado (más de media fuerza de la mano) que se apoya en otra
  cosa responde de lado cuatro veces más suave. Agarrado arriba de un cofre que gira sobre su arista de abajo, el
  agarre se mueve sobre todo de lado; sin esto, la mano lo sujetaba de lado en vez de dejarlo inclinarse o bajar.
- **Resbalar**: el agarre se suelta si lo sostenido queda a más de 0,5 m de la mano **con la mano al límite de su
  fuerza** durante 0,35 s (demasiado pesado, atascado), o a más de 1 m pase lo que pase. Girar rápido no hace soltar
  nada: quedarse atrás por el límite de velocidad no es esfuerzo.
- **Cargar pesa**: caminar se hace más lento según la fuerza que hacen las manos (hasta el 45 % de la velocidad).
- Todo lo ajustable está en `HandConfig` (`data/hands/dwarf_hands.tres`): ahí engancharán las mejoras (guantes de
  fuerza, más alcance, muñeca más firme…).

### Estabilidad

Objetivos de velocidad (no muelles rígidos), rigidez menor que 1 por pasada, todo impulso limitado, detección continua de
colisiones en los tesoros, amortiguación propia de cada tesoro (las monedas no ruedan para siempre). Medido con los bots
(sección 8): temblor de un objeto sostenido quieto ≈ 0,01 mm, nada atraviesa paredes, nada sale disparado.

Lo que hizo falta corregir al probar con los bots, por si vuelve a aparecer: las espadas apoyadas en diagonal contra
un travesaño no tenían una postura de reposo estable (ahora están acostadas en un soporte con dos niveles de horquillas);
la mano aparcada guardaba un objetivo inalcanzable y resbalaba; la mano que buscaba agarraba lo que la mira barría; y
los tres puntos de "ceder" de arriba.

## 4. Tesoros (TreasureData)

Cada tesoro es un `.tres` con: id, clave de nombre (traducible), valor, masa, forma, tamaño, material, fricción y
rebote (o los del material), fragilidad y velocidad de rotura, familia de sonido de impacto, rareza, amortiguación,
tinte y una escena de modelo opcional (para cuando haya modelos de verdad).

Valores actuales (**ilustrativos**, del documento de diseño; se ajustarán):

| Tesoro | Valor | Masa | Notas |
|---|---|---|---|
| Moneda | 1 | 30 g | |
| Bandeja de plata | 30 | 1,1 kg | bordes: se pueden llevar monedas encima |
| Copa | 50 | 0,4 kg | |
| Lingote | 100 | 2,5 kg | |
| Jarrón | 120 | 1,4 kg | **frágil**: se rompe en trozos sin valor, con mucho ruido |
| Espada | 150 | 1,6 kg | centro de masa hacia el puño |
| Gema (rubí, esmeralda, zafiro) | 250 | 80 g | |
| Corona | 500 | 0,9 kg | |
| Cofre | 1000 | 18 kg | necesita dos manos para levantarlo |

No hay inventario abstracto: para vender hay que llevar el objeto físicamente al cajón de la mazmorra, soltarlo dentro y
dejarlo quieto un instante.

## 5. Ruido y dragón (Noise and the dragon)

### Cómo nace el ruido

Cada tesoro mira sus contactos en `_integrate_forces` (Jolt da la velocidad de acercamiento antes de resolver el choque):

- **Impacto**: `sonoridad = material × superficie × √(½·masa reducida) × velocidad de acercamiento`. Los contactos en
  reposo no cuentan (se descuenta lo que la gravedad suma en un tick y hay un mínimo de 0,3 m/s), así que las
  microvibraciones no hacen ruido. Un mismo choque entre dos tesoros se cuenta una vez; cada cuerpo tiene un enfriamiento
  de 70 ms.
- **Roce**: se acumula la velocidad tangencial de los contactos y se emite cada 0,2 s.
- **Tocar al dragón**: cualquier roce con su cuerpo, ×2,5.
- **Rotura** (frágiles): ruido fuerte y trozos.
- **Pasos**: según el suelo; agachado, casi nada; sobre un montón de monedas, mucho.

### Cómo oye el dragón

```
percibido = sonoridad × min(1, 6 m / distancia) × factor_de_sala × sensibilidad(estado)
alerta   += percibido × 9 × (1 + perturbación)        (como mucho 70 por un solo ruido)
```

- La distancia se mide a la cabeza. Hasta 6 m oye todo a plena sonoridad; más lejos, baja con la distancia (a 12 m,
  la mitad). La sala mide casi 50 m: desde la entrada el dragón apenas oye, junto a su cabeza oye todo.
- `factor_de_sala`: guarida 1; pasillo de 0,85 a 0,12 según te alejas; mazmorra 0,06.
- `perturbación`: la suma de lo oído hace poco, que se desvanece en 1,6 s. Un golpe aislado casi no importa; una
  cascada de golpes seguidos sí: doce monedas cayendo a 4 m suben la alerta unos 45 puntos; una sola, 2.
- Tras 3 s sin ruido apreciable, la alerta baja sola (4, 3 o 2 puntos por segundo según el estado).
- Estados: **sueño profundo** < 30 ≤ **inquieto** < 60 ≤ **medio despierto** < 100 = **despierto** (derrota), con
  histéresis de 6 para bajar.
- La sensibilidad **solo** depende del estado (0,8 / 1 / 1,3), **nunca** del dinero ni del progreso.

El estado no se muestra en pantalla: se nota en el dragón. Dormido ronca, respira lento y echa humo por la nariz al
exhalar; inquieto, mueve la cola, se le crispa el cuerpo, resopla y asoma un brillo de brasas entre las escamas; medio
despierto, levanta la cabeza y la gira hacia el último ruido, entreabre los ojos (pupila de rendija) y gruñe; al
despertar, ruge, abre los ojos del todo, el pecho se le enciende y mira al enano. La barra de alerta solo existe en el panel de depuración (F3), para ajustar.

Calibración actual (bot `noise`, alerta ganada desde 0):

| Qué | Dónde | Alerta |
|---|---|---|
| moneda desde 3 cm | a 3 m | +0,8 |
| moneda desde 30 cm | a 3 m | +2 |
| rubí desde 30 cm | a 4 m | +2,3 |
| copa desde 30 cm | a 4 m | +7,6 |
| corona desde 50 cm | a 5 m | +15 |
| lingote desde 30 cm | a 5 m | +19 |
| espada desde 50 cm | a 5 m | +21 |
| lingote desde 1 m | a 8 m | +25 |
| cofre desde 30 cm | a 7 m | +37 |
| jarrón que se rompe | a 6 m | de +60 a +110 (según cómo se rompa: puede despertarlo) |
| moneda desde 30 cm | a 12 m | +1 |
| 12 monedas en cascada | a 4 m | +45 |

## 6. Partida, dinero y derrota

Una partida = una semilla. Las seis pilas de la guarida se reparten con plantillas (puente de bandeja con una copa
atrapada debajo, pirámide de lingotes, cofre apoyado en una roca y sobre una corona, espadas acostadas en un soporte,
jarrones en una cornisa, montón de monedas) sobre las calzadas de piedra y los zócalos de las columnas, en posiciones y
giros que cambian con la semilla; más un derrame fijo en el rellano de la entrada para aprender, unos sesenta tesoros
sueltos sobre el mar de oro y tres piezas valiosas de cebo junto a la cabeza y la pata del dragón. Lo suelto solo se
pone donde el oro es casi llano y lejos del cuerpo del dragón, apoyado por su punto más bajo y dormido, para que nada
resbale ni suene al empezar. Al empezar, las pilas se asientan 1,6 s tras un fundido
negro con el ruido silenciado, y lo que quedó quieto se pone a dormir (la física no gasta nada en lo que nadie toca).

Si el dragón despierta, se pierde todo lo de la partida y se vuelve a empezar con otra semilla. Todavía no hay
nada que sobreviva a una derrota.

**Escapar** gana la partida. La llave (`data/treasures/key.tres`: un tesoro más, de 1,5 kg, que no se vende y abre la
reja) descansa sobre la garra derecha del dragón, en un apoyo plano que forma parte de su cuerpo: levantarla limpia no
suena, arrastrarla es rozar al dragón (×2,5). Brilla, destella y marca su sitio con una columna de luz que se apaga en
cuanto se la toca (`scripts/props/key_glow.gd`). La reja (`scripts/world/gate.gd`) está cerrada con cadena y candado; si
la llave toca el candado, el arco salta, candado y cadena caen, la reja gira (es un `AnimatableBody3D`, empuja lo que
tenga delante) y entra la luz del día. Cruzarla pasa la partida a `ESCAPED` y la pantalla final dice cuánto oro te
llevas. Cerca de la reja cerrada, el HUD dice dónde está la llave.

## 7. Rendimiento

- Los tesoros duermen en cuanto se quedan quietos; los montones grandes de monedas son decorado (MultiMesh, sin física)
  con unas pocas monedas físicas encima, y la transición no se nota porque las físicas se ven igual.
- Colisiones simples: cilindros, cajas y envolventes convexas (nada de mallas cóncavas en objetos que se mueven).
- El mar de oro es un solo `HeightMapShape3D` (una rejilla de alturas), no miles de monedas: lo que se ve son
  monedas dibujadas por el shader y un MultiMesh de objetos medio hundidos, sin física.
- Medido sin ventana (bot `perf`): con los 138 tesoros despiertos a la vez, la física tarda unos 6 ms por tick en este
  contenedor sin GPU; a los 3 s vuelven a dormir todos.
- Gráficos: sombras solo en las pocas luces que las necesitan (braseros cercanos, el haz), las escamas del dragón
  pierden detalle con la distancia, todas las texturas con mipmaps, decorado por MultiMesh.

## 8. Pruebas

`tools/run_tests.sh` lanza cada prueba sin ventana. Un bot maneja los controles de verdad (apunta la vista, mantiene los
botones de las manos, camina) y mide lo que hace la física:

| Prueba | Qué comprueba |
|---|---|
| `settle` | 5 s sin tocar nada: las pilas siguen dormidas, nada atraviesa el suelo ni se hunde en el oro, el dragón no oye nada |
| `idle` | 8 s sin tocar nada después de asentarse: el tesoro no hace ningún ruido |
| `gold` | la colisión del mar de oro coincide con la altura que usa el juego en toda la sala |
| `hold` | una mano levanta una copa y la sostiene: sin temblor ni bamboleo; sigue derecha al girar rápido |
| `heavy` | el cofre: una mano no lo levanta (y se le resbala), una mano lo inclina por un borde, dos manos lo levantan |
| `park` | la izquierda sostiene la copa A aparcada mientras la derecha levanta la B; al soltar la derecha, la izquierda sigue sin saltos |
| `wall` | empujar un lingote sostenido contra una pared: se para y se resbala, nunca la atraviesa ni sale disparado |
| `tray` | bandeja con 8 monedas llevada con dos manos 3 m: no se cae ninguna |
| `extract` | sacar la copa atrapada bajo el puente de bandeja sin ruido |
| `pinned` | **el criterio de éxito**: una mano levanta una punta del cofre (18 kg), se aparca; la otra saca la corona atrapada debajo y la deja en el suelo; se baja el cofre y se suelta. El dragón sigue dormido (alerta total ≈ 8) |
| `carry` | llevar una copa de la guarida al cajón y venderla: +50 |
| `key` | la llave queda quieta sobre la garra al asentarse, brilla, no suena, y el cajón no la compra |
| `escape` | la llave toca el candado: salta, la reja se abre del todo y al cruzarla la partida se gana con el oro vendido |
| `quiet` | bajar del rellano por la escalera y cruzar la calzada (silencio), agachado más cerca (silencio), meterse en el oro (suena) y volver a subir a la piedra |
| `noise` | la tabla de calibración de la sección 5 (y que la distancia amortigua, lo pesado suena más, la cascada mucho más) |
| `lose` | despertar al dragón pierde la partida; reiniciar empieza otra con 0 monedas |
| `perf` | coste de la física con todo despierto |

`tools/shots.gd` saca capturas desde puntos fijos (necesita GPU o un driver por software).

## 9. Qué está decidido, qué es ejemplo y qué falta decidir

**Decidido (del documento de diseño):** dos manos físicas independientes como prioridad; agarre por fuerzas, sin
teletransporte ni desactivar colisiones; ruido según masa, velocidad, material y distancia, con impactos aislados vs.
seguidos; cuatro estados del dragón contados con animación y sonido; despertarlo pierde todo; la sensibilidad no
escala con el dinero; transporte físico para vender; nada de minijuegos ni QTE; interfaz mínima; inglés, chino
simplificado y español.

**Decisiones de implementación de este prototipo (se pueden cambiar):** el esquema de "mano activa / aparcada" para
manejar dos manos con un ratón; buscar agarrando lo que la mira detiene; la mano que cede al límite; la regla de
resbalar; las fórmulas y números de ruido y alerta;
los tamaños de las salas; el cajón de venta como tienda.

**Ejemplos o provisionales:** todos los valores y masas de los tesoros, la lista de tesoros, las plantillas de pilas,
los controles concretos, los sonidos (sintetizados, provisionales), el cajón de venta. Los modelos, la sala y la luz
son definitivos en estilo pero se pueden rehacer en cualquier momento: son scripts.

**Pendiente de decidir:**

- Cómo se justifica la tienda (quién compra en la mazmorra) y cómo se ve.
- Qué se gana al escapar más allá de la partida (ahora solo la pantalla final con el oro vendido).
- Si algo sobrevive a una derrota (metaprogresión) o el reinicio es total.
- Qué mejoras hay y qué tocan (la estructura `HandConfig` ya está pensada para ellas).
- Si el ronquido del dragón debería tapar parte del ruido (idea, no implementada: daría un ritmo para hacer lo ruidoso
  al roncar).
- Si el enano puede empujar o pisar tesoros sin hacer ruido (ahora los pasos sobre monedas suenan y los tesoros que
  toca con el cuerpo pueden caer).
- La escala de dificultad entre partidas.

## 10. Arte y escenario (Art)

Referencia de estilo: de cuento, luminoso y saturado (inspirado en *Librarian: Tidy Up the Arcane Library!*, sin copiar
nada), pero medieval y subterráneo: mucha madera de roble (columnas, techo artesonado, cerchas, puertas, suelos),
hierro negro y piedra gris labrada; luz cálida de fuego y velas contra sombras que nunca llegan al negro, estandartes
azules y rojos, oro que brilla aunque no le dé una lámpara y un resplandor suave en todo lo que emite luz. Sin cielo:
la sala está bajo la montaña. Formas claras y detalle pintado en los shaders, no fotorrealista. La sala es enana
(de piedra tallada, geometría de rombos y runas sin texto) y el oro llena todo. No hay texto en ninguna
textura: lo que se lee está en la interfaz y se traduce.

### Cómo se hace

Cada modelo es un script de Python para Blender en `dragon/blender/` que construye la malla con código (perfiles
revolucionados, extrusiones, biseles, tubos), asigna materiales **por nombre** y exporta un GLB a
`game/assets/models/`. En Godot, `scripts/world/kit.gd` saca piezas del GLB por nombre y `mat_lib.gd` cambia cada
material por el del juego (shaders de piedra, oro, escamas…). Así el arte se puede rehacer, ajustar y versionar como
código, y los materiales se ajustan sin volver a Blender. `tools/preview.tscn` enseña cada pieza suelta con la luz del
juego.

### La sala

Una nave de 32 × 48 m y 18 m de alto. Se entra por un rellano con balaustrada a la altura de la mazmorra; una escalera
baja a las calzadas de piedra que cruzan el mar de oro hasta una plataforma frente al dragón. Seis columnas enormes con
zócalos, muros con relieves, arcos, braseros en pedestales, faroles colgantes, dos estatuas de reyes enanos y la gran
puerta al fondo, detrás de la montaña de oro donde duerme el dragón. El enano sube solo los escalones bajos (hasta
55 cm), así que puede salir del oro a la calzada sin saltar.

- **El mar de oro** (`gold_sea.gd`): una altura base, la montaña bajo el dragón, dunas que crecen hacia las paredes y se
  calman cerca del cuerpo, un lecho hundido con la forma de su panza (datos de `dragon.json`) y una bajada suave hacia
  las calzadas. El shader dibuja monedas, destellos y huecos; un MultiMesh siembra objetos medio hundidos (escudos,
  yelmos, candelabros, cofres abiertos, espadas clavadas, gemas, estatuillas…), siempre lejos de los caminos y del
  dragón. Los tesoros físicos caen y descansan sobre la misma altura que se ve.
- **La luz**: braseros cálidos, dos grandes lámparas de velas colgadas sobre la nave, faroles en las naves laterales,
  luces de relleno doradas sobre el oro, luz ambiente suave (las sombras nunca son negras) y un haz frío desde
  una grieta del techo sobre la cabeza del dragón y su llave. Tonemapping ACES con más saturación y un bloom amplio. En
  el navegador no hay SSAO, SSIL ni niebla volumétrica, así que la luz ambiente es algo mayor.
- **Color**: de las columnas cuelgan estandartes azules y rojos con un emblema de yunque y corona; el resto es roble,
  hierro, piedra gris y oro.
- **Madera** (lo medieval): las seis grandes columnas son de roble (un núcleo de tablones con cuatro postes redondos en
  las esquinas, flejes de hierro con remaches de latón, un cinturón tallado donde arrancan los arcos y ménsulas curvas
  arriba que cargan las cerchas) sobre una base de piedra; el techo es un artesonado de roble con vigas oscuras, paneles
  de tablas y bollones dorados; los nichos de los muros tienen paneles de roble; cerchas de roble con herrajes cruzan la
  nave y de ellas cuelgan los candelabros de rueda de carreta con velas; la gran puerta es de tablones de roble con flejes y clavos de hierro; el
  rellano tiene suelo de tablas; hay barriles, cajas, una vagoneta llena de oro y una escalera apoyada en una columna, y
  en la mazmorra otra rueda de velas, barriles y una caja. La madera lleva una textura de veta con su mapa de
  relieve (`wood.png`, `wood_nrm.png`, de `gen_textures.py`). La piedra es gris, con manchas amplias y poco grano.

### El dragón

Unos 32 m de la cola al hocico, enroscado sobre la montaña con la cabeza hacia la plataforma. Malla hecha por
secciones a lo largo de una curva (cuerpo, cuello, cabeza con cejas, mandíbula y fosas), patas, alas plegadas, cuernos,
púas y garras; 33 huesos (columna, cuello, cabeza, cola, patas, alas) con pesos suaves. Shaders propios: escamas
superpuestas y placas en el vientre con un brillo de brasas entre ellas que crece con la alerta; cuernos; membranas de
las alas; ojos ámbar de pupila de rendija con párpados.

`dragon_model.gd` lo pone en pose cada frame a partir del estado (`dragon.gd`): respiración (el pecho se hincha), la
cola que se mueve, la cabeza que se levanta y se gira hacia el último ruido, los párpados, el humo de la nariz al
exhalar y el brillo del pecho. Su colisión son esferas a lo largo del cuerpo (también en `dragon.json`), que además
sirven para no poner tesoros encima de él.

### Las manos

Guanteletes enanos de cuero con placas de acero y remates dorados: palma, cuatro dedos y pulgar con bisagras que se
cierran según lo que agarran, y un antebrazo (brazal de acero y manga acolchada) que sale del guantelete hacia el
hombro y se estira si la mano está lejos, así que los brazos siempre entran desde las esquinas de abajo de la pantalla.
En reposo se ven por el dorso, un poco giradas hacia dentro.

### Tesoros

Cada tesoro sigue teniendo colisiones simples (cilindros, cajas, envolventes convexas) en `treasure_factory.gd`; lo que
se ve es la pieza `t_*` del kit, con las mismas medidas y el mismo origen, escalada por `TreasureData.size`. Las gemas
toman el color de su tipo (rubí, esmeralda, zafiro).
