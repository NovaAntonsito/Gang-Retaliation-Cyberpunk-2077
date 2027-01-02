# Changelog - Gang Retaliation

## [1.8.0] - 2027-01-02

### English

#### Added
- **Killing V earns a name:** a gang member who kills V becomes a Nemesis after you reload, and a Nemesis who kills V gains renown (at most once per in-game day). New recruits lie low for one in-game day. New setting, on by default.
- **Fixer standing:** each fixer remembers how you handle their contracts. Every accepted contract that runs out of time lowers that fixer's pay by 10%, down to half. Every completed one raises it by 10%, up to 20% above normal. The Bounty Board shows your standing with each fixer; hover over one to see the gangs they cover and how many contracts you were paid for or failed.

#### Changed
- Abandoning an accepted contract now costs half its pay. It doesn't affect your standing.
- The target of a contract you accepted no longer turns up in raids, police hunts or gang car wars, where someone else could kill them first.

#### Fixed
- A contract lost because someone else took the target down is now offered again once the target is back. The offer used to be dropped if they weren't back the next day.
- Offers that expire without being accepted now say "You never took the job" instead of "Time ran out".
- Stronghold guards who end up inside a pillar or cut off behind a wall are moved back to a free spot while you aren't looking.
- **Last one standing flees** and Nemesis backup during gigs now count every enemy who has hurt V, not only the ones V has hit.

### Español

#### Añadido
- **Matar a V da fama:** un pandillero que mata a V se convierte en Némesis cuando vuelves a cargar la partida, y un Némesis que mata a V gana renombre (como máximo una vez por día del juego). Los recién reclutados se mantienen ocultos durante un día del juego. Ajuste nuevo, activado por defecto.
- **Reputación con los fixers:** cada fixer recuerda cómo cumples sus contratos. Cada contrato aceptado que se queda sin tiempo baja un 10% lo que paga ese fixer, hasta la mitad. Cada contrato cumplido lo sube un 10%, hasta un 20% por encima de lo normal. El tablón de recompensas muestra tu reputación con cada uno; pasa el cursor sobre uno para ver qué bandas cubre y cuántos contratos cobraste o fallaste.

#### Cambiado
- Abandonar un contrato aceptado ahora cuesta la mitad de su paga. No afecta a tu reputación.
- El objetivo de un contrato que aceptaste ya no aparece en redadas, persecuciones policiales ni guerras de bandas en coche, donde otro podría matarlo antes.

#### Corregido
- Un contrato perdido porque otro derribó al objetivo ahora se vuelve a ofrecer cuando el objetivo regresa. Antes la oferta se descartaba si no había vuelto al día siguiente.
- Las ofertas que vencen sin aceptarse ahora dicen "Nunca aceptaste el trabajo" en vez de "Se acabó el plazo".
- Los guardias de una guarida que acaban dentro de un pilar o aislados tras una pared vuelven a un sitio libre mientras no los miras.
- **El último en pie huye** y los refuerzos de Némesis durante los encargos ahora cuentan a todos los enemigos que han herido a V, no solo a los que V ha golpeado.

## [1.7.8] - 2026-12-30

### English

#### Added
- New setting **Fallen Nemeses kept per gang** (0 to 30, default 20): each gang keeps only its most recently fallen Nemeses, and older ones are removed for good. Set it to 0 to keep all of them, but larger lists can cause slowness and stutter. **To keep every fallen Nemesis from an existing campaign, set it to 0 right after updating.** A copy of the data file is saved before the first cleanup.
- New setting **Flee after losing an arm**, separate from **Last one standing flees**: turning one off no longer turns off the other. It is on by default.
- **Combat Evolved support:**
  - Gang members it scares off count as fled when they get away, so they can become Nemeses. Their gang doesn't call them back into the fight, and they are gone after a few seconds out of sight.
  - Enemies who run out of ammo and drop out of the fight, or stand still unarmed for 10 seconds, run away unless there is a gun nearby to pick up. They don't become Nemeses. **Flee after losing an arm** turns this on or off.
  - Enemies who go down from crippled limbs with health left count as knocked out, not killed.
  - Its body cleanup leaves Gang Retaliation's dead and knocked-out enemies alone, even while V is carrying them.
  - The first time it is found, **Last one standing flees** is turned off, because Combat Evolved has its own panic. This happens once, so you can turn it back on.
- **Night City Remembers support:**
  - Gang size and gang wars affect each other. A gang V has thinned out fights its wars with less strength, wars cost both sides members, and turf brings new recruits. The Territory screen shows how many members a weakened gang has left. Larger gangs also get more of the bounties. New setting in the War section, on by default; needs Night City Remembers 3.10.0 or newer.
  - Its optional Spawn Culling leaves Gang Retaliation's enemies alone.
- **Street Sense support:** stronghold guards and other Gang Retaliation enemies notice V at normal range. Disguises still help.

#### Changed
- **Performance:** gang wars and car hunts by car no longer freeze the game for several seconds when they start. Car ambushes, chases and fleeing Nemeses also cause less stutter, and so does the Nemesis list, which used to be rebuilt every 30 seconds.
- **Safer saving:** Nemesis data is now saved in small steps, which avoids a short stutter, and a second copy is kept. If a crash ever damages the main file, the mod loads the copy instead of starting over.
- A Nemesis whose body is blown apart is now dead for good, even if they were already down. The return chance setting's description now also says correctly which deaths are permanent.
- A ganger who runs after losing an arm no longer stops the last one standing from fleeing in the same fight.
- Gang wars and Nemesis changes now update as soon as a new day starts. Before, skipping time several times in a row could count as a single day.
- Car chases start better: the crew starts closer, on the same road level as V, and already at speed.
- Gang wars and car hunts: if V attacked a side, even while it was already leaving, its survivors no longer turn neutral once the fight is over. They keep fighting while they can see V, and turn on V if they notice V on their way home. V can still hide from them, and they then go back to their car or leave on foot.
- Ambushes and chases: hiding now works once nobody has seen V for 60 seconds (was 30 seconds out of combat), even if the game still counts V as in combat. The crew then leaves, but stays hostile and turns on V if they notice V again.
- Random ambushes, chases, shootouts and raids no longer start on top of a street shootout, or while the last crew is still leaving nearby. There are now also at least 5 quiet minutes between them, and reloading or restarting the game no longer resets the wait after a shootout or raid.
- Crews who come by car for an ambush or chase now run back to it and drive home once it is over, instead of walking off. If they can't, they run home on foot, and still fight if they notice V. Shooting their car makes them stop, get out and fight.

#### Fixed
- A body V has carried for a while no longer vanishes while being loaded into a trunk, so the arrest counts.
- Stronghold guards no longer stay sunk in the floor when they spawn before it has loaded.
- Chase cars no longer spawn in mid air, and one that freezes where it spawned is moved to another spot on the road.
- Ambushes and chases by car: the crew now matches the car's real seats. Nobody is left standing where they spawned because the car was full, four-seaters can bring a full crew to a chase, and a Nemesis without escorts drives.
- Survivors and fleeing enemies no longer vanish while V is looking at them.
- Car hunts and gang wars by car: a crew member who ends up stuck inside a wall, cut off from the fight, is now moved to open ground.
- Chase crews keep fighting if the game unloads them and loads them back in.
- V can take a chase crew's car without the chase breaking: the crew carries on on foot, and V keeps the car after getting away.
- Survivors of an ambush who recognize V again now fight, instead of vanishing.
- Enemies who escaped no longer reappear nearby after the game unloads them, or after loading a save.
- A fleeing enemy no longer turns around and walks back to V.
- Gang members told to run no longer teleport, sometimes into walls or buildings, when they can't walk to where they were sent. The same goes for crew members sent back to a car they can't walk to while V is watching, and nobody is put on a roof they can't get down from.
- An enemy who flees while the survivors of a car hunt are leaving is no longer sent back to the car.
- A fleeing enemy is no longer sent back into the fight during gang wars, car hunts and street skirmishes.
- Gang members driving off in the middle of a car hunt or gang war by car are no longer pulled out of the moving car.
- An enemy in an ambush or street skirmish no longer flees as the last one standing while others in the group are still up.
- Some Barghest and Voodoo Boys members no longer hurt their own crew: the game didn't count them as part of their gang.
- A knocked-out enemy no longer becomes a Nemesis as if they had escaped.
- A Nemesis who is knocked out and then killed now counts as killed, so their return is no longer guaranteed.
- Enemies who lose an arm and only have a melee weapon left now run away, instead of standing in front of V without attacking.
- Female Nemeses made from named characters no longer get men's names.
- Minor activities that need every enemy taken out can no longer get stuck because one ran away: their enemies don't flee until the activity is finished.
- NCPD reward texts now show how much V was paid, instead of "None".

### Español

#### Añadido
- Nuevo ajuste **Némesis caídos por banda** (de 0 a 30, por defecto 20): cada banda conserva solo sus Némesis caídos más recientes, y los más antiguos se eliminan para siempre. Con 0 se conservan todos, pero las listas más grandes pueden causar lentitud y tirones. **Para conservar todos los Némesis caídos de una campaña existente, hay que ponerlo en 0 justo después de actualizar.** Se guarda una copia del archivo de datos antes de la primera limpieza.
- Nuevo ajuste **Huir al perder un brazo**, separado de **El último en pie huye**: desactivar uno ya no desactiva el otro. Está activado por defecto.
- **Compatibilidad con Combat Evolved:**
  - Los pandilleros a los que asusta cuentan como huidos si logran escapar, así que pueden convertirse en Nemeses. Su banda no los llama de vuelta a la pelea, y desaparecen tras unos segundos fuera de la vista.
  - Los enemigos que se quedan sin munición y dejan de pelear, o pasan 10 segundos quietos y sin arma, huyen, salvo que haya un arma cerca que recoger. No se convierten en Nemeses. **Huir al perder un brazo** lo activa o desactiva.
  - Los enemigos que caen por tener las extremidades inutilizadas y aún con vida cuentan como inconscientes, no como muertos.
  - Su limpieza de cuerpos no toca a los enemigos muertos o inconscientes de Gang Retaliation, ni siquiera mientras V los lleva en brazos.
  - La primera vez que se detecta, **El último en pie huye** se desactiva, porque Combat Evolved ya tiene su propio pánico. Ocurre una sola vez, así que puedes volver a activarlo.
- **Compatibilidad con Night City Remembers:**
  - El tamaño de las bandas y las guerras se afectan entre sí. Una banda diezmada por V libra sus guerras con menos fuerza, las guerras cuestan miembros a ambos bandos y el territorio atrae nuevos reclutas. La pantalla de Territorio muestra cuántos miembros le quedan a una banda debilitada. Las bandas más grandes también reciben más de las recompensas. Nuevo ajuste en la sección Guerra, activado por defecto; requiere Night City Remembers 3.10.0 o posterior.
  - Su opción de reducir las apariciones (Spawn Culling) no toca a los enemigos de Gang Retaliation.
- **Compatibilidad con Street Sense:** los guardias de las guaridas y los demás enemigos de Gang Retaliation detectan a V a la distancia normal. Los disfraces siguen ayudando.

#### Cambiado
- **Rendimiento:** las guerras de bandas y cacerías en auto ya no congelan el juego varios segundos al empezar. Las emboscadas en auto, las persecuciones y los Némesis que huyen también causan menos tirones, igual que la lista de Némesis, que antes se rehacía cada 30 segundos.
- **Guardado más seguro:** los datos de los Némesis ahora se guardan en pasos pequeños, lo que evita un tirón breve, y se conserva una segunda copia. Si un cierre inesperado daña el archivo principal, el mod carga la copia en vez de empezar de cero.
- Un Némesis cuyo cuerpo queda destrozado ahora muere para siempre, aunque ya estuviera en el suelo. La descripción de la probabilidad de regreso también indica bien qué muertes son definitivas.
- Un pandillero que huye tras perder un brazo ya no impide que el último en pie huya en la misma pelea.
- Las guerras de bandas y los cambios de los Némesis se actualizan en cuanto empieza un nuevo día. Antes, saltar el tiempo varias veces seguidas podía contar como un solo día.
- Las persecuciones en auto empiezan mejor: la banda aparece más cerca, al mismo nivel de la calle que V y ya en marcha.
- Guerras de bandas y cacerías en auto: si V atacó a un bando, aunque ya se estuviera yendo, sus supervivientes ya no se vuelven neutrales al terminar la pelea. Siguen peleando mientras vean a V, y atacan si detectan a V de camino a casa. V todavía puede esconderse de ellos, y entonces vuelven a su auto o se van a pie.
- Emboscadas y persecuciones: esconderse ahora funciona cuando nadie ha visto a V durante 60 segundos (antes, 30 segundos fuera de combate), aunque el juego siga contando a V en combate. La banda se va, pero sigue hostil y ataca a V si vuelve a detectarle.
- Las emboscadas, persecuciones, tiroteos y redadas al azar ya no empiezan encima de un tiroteo callejero, ni mientras la última banda aún se está yendo cerca. Además, ahora hay al menos 5 minutos de calma entre ellos, y cargar partida o reiniciar el juego ya no borra la espera tras un tiroteo o una redada.
- Las bandas que llegan en auto para una emboscada o persecución ahora vuelven corriendo al auto y se van a casa cuando termina, en vez de irse andando. Si no pueden, se van corriendo a pie, y siguen peleando si notan a V. Si V dispara a su auto, paran, se bajan y pelean.

#### Corregido
- Un cuerpo que V ha llevado un buen rato ya no desaparece al meterlo en el maletero, así que el arresto cuenta.
- Los guardias de las guaridas ya no se quedan hundidos en el suelo cuando aparecen antes de que cargue.
- Los autos de persecución ya no aparecen en el aire, y el que se queda congelado donde apareció se lleva a otro punto de la carretera.
- Emboscadas y persecuciones en auto: el grupo ahora corresponde a los asientos reales del auto. Nadie se queda plantado donde apareció por falta de asiento, los autos de cuatro plazas pueden llevar un grupo completo a una persecución, y un Némesis sin escoltas conduce.
- Los supervivientes y los enemigos que huyen ya no desaparecen mientras V los está mirando.
- Cacerías y guerras de bandas en auto: un miembro de la banda que queda atrapado dentro de una pared, aislado de la pelea, ahora se lleva a terreno libre.
- Las bandas de una persecución siguen peleando si el juego las descarga y las vuelve a cargar.
- Se puede tomar el auto de la banda que persigue a V sin romper la persecución: la banda sigue a pie y el auto se conserva al escapar.
- Los supervivientes de una emboscada que vuelven a reconocer a V ahora pelean, en vez de desaparecer.
- Los enemigos que escaparon ya no reaparecen cerca después de que el juego los descargue, ni al cargar una partida.
- Un enemigo que huye ya no da la vuelta y camina de regreso hacia V.
- Los pandilleros a los que se manda correr ya no se teletransportan, a veces dentro de paredes o edificios, cuando no pueden llegar a pie a su destino. Lo mismo vale para quienes vuelven a un auto al que no pueden llegar a pie mientras V los mira, y ya nadie acaba en un techo del que no puede bajar.
- Un enemigo que huye mientras los supervivientes de una cacería en auto se marchan ya no es enviado de vuelta al auto.
- Un enemigo que huye ya no es enviado de vuelta a la pelea en guerras de bandas, cacerías en auto y escaramuzas callejeras.
- A los miembros de una banda que se van en auto en plena cacería o guerra de bandas ya no se les saca del auto en marcha.
- Un enemigo en una emboscada o escaramuza callejera ya no huye como último en pie mientras quedan otros del grupo en pie.
- Algunos miembros de Barghest y Voodoo Boys ya no hieren a su propio grupo: el juego no los contaba como parte de su banda.
- Un enemigo inconsciente ya no se convierte en Némesis como si hubiera escapado.
- Un Némesis noqueado y luego asesinado ahora cuenta como muerto, así que su regreso ya no está garantizado.
- Los enemigos que pierden un brazo y solo tienen un arma cuerpo a cuerpo ahora huyen, en vez de quedarse delante de V sin atacar.
- Las Nemeses creadas a partir de personajes con nombre propio ya no reciben nombres de hombre.
- Las actividades menores que exigen acabar con todos los enemigos ya no se quedan bloqueadas porque uno huyó: sus enemigos no huyen hasta que la actividad termina.
- Los mensajes de recompensa de la NCPD ahora muestran cuánto se le pagó a V, en vez de "None".

## [1.7.7] - 2026-12-23

### English

#### Fixed
- Headshots and quickhacks on stronghold guards in an idle pose now take effect at once, instead of waiting for the animation to finish.
- Cyberpsychosis on a gang member now makes them and the rest of their group fight each other right away.

### Español

#### Corregido
- Los tiros en la cabeza y los hackeos rápidos a guardias de guaridas en una pose de reposo ahora surten efecto al momento, sin esperar a que termine la animación.
- Usar Ciberpsicosis en un pandillero ahora hace que él y el resto de su grupo se ataquen entre sí de inmediato.

## [1.7.6] - 2026-12-22

### English

#### Added
- **Translation support.** Other languages can now be added as separate mods, including phone texts, quests and nicknames. The optional Translation Kit download has a guide and a starter file for each language.

#### Changed
- **Fixer and district names** now follow the game's language.
- **Spanish:** gang names now match the game's own Spanish names, and the remaining English terms (Bounty Board, gigs, intel) are translated.

#### Fixed
- The Territory screen's columns no longer get mixed up in languages that translate the district names.
- Long trait names no longer run off the Nemesis cards.
- The totals at the top right of the menu no longer overlap the gang names in longer languages.
- Failed bounties on the Bounty Board no longer run into the next card when the reason is long.

### Español

#### Añadido
- **Soporte para traducciones.** Ahora se pueden añadir otros idiomas como mods aparte, incluidos los mensajes del teléfono, las misiones y los apodos. La descarga opcional Translation Kit tiene una guía (en inglés) y un archivo de inicio para cada idioma.

#### Cambiado
- **Los nombres de fixers y distritos** ahora siguen el idioma del juego.
- **Español:** los nombres de las bandas ahora coinciden con los del juego en español, y se han traducido los términos que seguían en inglés (Bounty Board, gigs, intel).

#### Corregido
- Las columnas de la pantalla de Territorio ya no se desordenan en los idiomas que traducen los nombres de los distritos.
- Los rasgos largos ya no se salen de las tarjetas de Némesis.
- Los totales de la parte superior derecha del menú ya no se superponen con los nombres de las bandas en los idiomas más largos.
- Los contratos fallidos ya no invaden la tarjeta siguiente en la pantalla de recompensas cuando el motivo es largo.

## [1.7.5] - 2026-12-22

### English

#### Added
- **Street gangs follow territory.** The gangs hanging out on the streets of a district now match who controls it: a gang with 60% of a district gets about 60% of its street groups. Their cars and motorcycles change with them, in gang colors where the game has them. Scavenger groups always stay, since they have no real turf. Groups that the game only unlocks after a gig or activity count once they're unlocked. Groups only change while V is far away. Gigs, quests and scanner hustles are not affected. Works in every district except Downtown and Corporate Plaza. In Dogtown only the street corner groups change: Barghest's military positions stay. It can be turned off with the new setting "Street gangs follow territory".

#### Changed
- **6th Street drives its own cars.** Their ambushes and convoys now use cars in 6th Street colors instead of generic ones.
- **The Animals also drive pickups.** The Thorton Mackinaw joins their ambush and convoy cars.

#### Fixed
- **Possible crash near strongholds.** Guards' idle poses are now set up one at a time, in a safer way.
- **Stronghold guards under the floor.** A guard is less likely to spawn below a floor that hasn't loaded yet.
- **Stronghold guards respawning for no reason.** A guard or boss already in place could be removed and spawned again about 30 seconds later.
- **Chase cars.** Chases can now use traffic near you at any height, not just close to sea level.

### Español

#### Añadido
- **Las bandas callejeras siguen el territorio.** Las bandas que pasan el rato en las calles de un distrito ahora reflejan quién lo controla: una banda con el 60% de un distrito tiene cerca del 60% de sus grupos callejeros. Sus coches y motos cambian con ellos, con los colores de la banda cuando el juego los tiene. Los grupos de Scavengers siempre se quedan, porque no tienen territorio real. Los grupos que el juego solo desbloquea tras un encargo o actividad cuentan cuando se desbloquean. Los grupos solo cambian mientras V está lejos. No afecta a encargos, misiones ni trabajos del escáner. Funciona en todos los distritos salvo Downtown y Corporate Plaza. En Dogtown solo cambian los grupos de las esquinas: las posiciones militares de Barghest se quedan. Se puede desactivar con el nuevo ajuste "Las bandas callejeras siguen el territorio".

#### Cambiado
- **6th Street conduce sus propios coches.** Sus emboscadas y convoyes usan ahora coches con los colores de 6th Street en lugar de genéricos.
- **Los Animals también conducen camionetas.** La Thorton Mackinaw se suma a sus coches de emboscada y convoy.

#### Corregido
- **Posible cierre del juego cerca de las guaridas.** Las poses de los guardias se preparan ahora de una en una y de forma más segura.
- **Guardias de guaridas bajo el suelo.** Es menos probable que un guardia aparezca por debajo de un suelo que aún no se ha cargado.
- **Guardias de guaridas que reaparecían sin motivo.** Un guardia o jefe que ya estaba en su sitio podía desaparecer y volver a aparecer unos 30 segundos después.
- **Coches de persecución.** Las persecuciones ya pueden usar el tráfico cercano a cualquier altura, no solo cerca del nivel del mar.

## [1.7.1] - 2026-12-21

### English

#### Changed
- **Gang wars are more varied.** Any gang can now start a war, not just the strongest one: stronger gangs still attack more often, but weaker ones get their turn too. A new setting, "Turf incursions (% of new wars)", sets how many wars are pushes into districts a gang already has a foothold in; the rest are power grabs on any district held by a weaker gang. The default is 25%, so wars no longer pile up in the few shared districts like Pacifica.
- **Gang wars follow borders.** A power grab can only hit a district next to the attacking gang's own turf, so rivals fight their real neighbors: Maelstrom and the Tyger Claws, 6th Street and the Wraiths, Barghest and Pacifica. The districts around City Center all count as neighbors of each other.
- **Scavengers start with a foothold.** A new campaign gives them 15% of Coastview and Wellsprings, where their bands gather. They have no real turf, so a new setting, "Scavengers strike anywhere (% of their power grabs)", lets some of their attacks ignore borders. The default is 10%.
- **More frequent gang wars.** The default "New war (% per day)" is now 70% instead of 30%, so a new war starts about every other day and two are usually running. If your saved setting is still the old default of 30%, it's moved to 70% once when you first load this version; any other value you chose is kept.
- **A failed attack leaves a smaller mark.** When the defender holds, the attacker keeps only half of the influence it gained in that war. Defenders stay clearly in charge, but repeated attacks still slowly build a foothold.
- **Attackers have a better chance.** Wars now last 2 to 5 days instead of 2 to 4, and each day of fighting moves a little more influence, so a stronger attacker can actually take a district instead of almost always being held off.

#### Fixed
- **Gang members no longer get stuck in the ground after leaving a car.** Someone who steps out of a car parked at an angle (on a slope or a canal bank) and ends up under the road or inside the slope is moved back onto the surface after about 2 seconds.
- **Stronghold guards no longer end up inside buildings.** A guard starting an idle pose now turns to face open space first, so the pose can't carry them through a wall. If one still ends up sealed off behind a wall (during a fight, for example), they're moved back out of sight after about 2 seconds.
- **On a controller, the expanded fallen list on the gangs screen now scrolls the same way as its scroll bar** (stick left moves the bar left).
- **Gang wars no longer show negative days after loading an older save.** Running wars now keep their progress instead of freezing until the game's clock catches up. History events from after the loaded save show "Unknown" instead of a future day, and Nemeses killed after that point no longer count as recent losses until their day comes.

### Español

#### Cambiado
- **Las guerras de bandas son más variadas.** Ahora cualquier banda puede empezar una guerra, no solo la más fuerte: las más fuertes siguen atacando más a menudo, pero las más débiles también tienen su turno. Un nuevo ajuste, "Incursiones de territorio (% de guerras nuevas)", fija cuántas guerras son entradas en distritos donde una banda ya tiene presencia; el resto son golpes de poder contra cualquier distrito de una banda más débil. Por defecto es 25%, así que las guerras ya no se amontonan en los pocos distritos compartidos como Pacifica.
- **Las guerras de bandas siguen las fronteras.** Un golpe de poder solo puede caer en un distrito junto al territorio de la banda atacante, así que los rivales luchan contra sus vecinos reales: Maelstrom y los Tyger Claws, 6th Street y los Wraiths, Barghest y Pacifica. Los distritos alrededor del Centro cuentan todos como vecinos entre sí.
- **Los Scavs empiezan con presencia.** Una campaña nueva les da un 15% de Coastview y Wellsprings, donde se juntan sus bandas. No tienen territorio real, así que un nuevo ajuste, "Scavs atacan en cualquier sitio (% de sus golpes de poder)", deja que parte de sus ataques ignore las fronteras. Por defecto es 10%.
- **Guerras de bandas más frecuentes.** El valor por defecto de "Guerra nueva (% por día)" pasa de 30% a 70%, así que empieza una guerra nueva más o menos cada dos días y normalmente hay dos en marcha. Si tu ajuste guardado sigue en el antiguo valor por defecto de 30%, pasa a 70% una sola vez al cargar esta versión por primera vez; cualquier otro valor que hayas elegido se conserva.
- **Un ataque fallido deja menos huella.** Cuando el defensor resiste, el atacante solo conserva la mitad de la influencia que ganó en esa guerra. El defensor sigue claramente al mando, pero los ataques repetidos aún van creando presencia poco a poco.
- **Los atacantes tienen más posibilidades.** Las guerras ahora duran de 2 a 5 días en lugar de 2 a 4, y cada día de lucha mueve algo más de influencia, así que un atacante más fuerte puede llegar a quedarse con un distrito en lugar de ser rechazado casi siempre.

#### Corregido
- **Los pandilleros ya no se quedan atrapados en el suelo al bajar de un coche.** Quien baja de un coche aparcado en ángulo (en una pendiente o la orilla de un canal) y acaba bajo la carretera o dentro de la pendiente vuelve a la superficie en unos 2 segundos.
- **Los guardias de las guaridas ya no acaban dentro de edificios.** Un guardia que empieza una pose ahora se gira hacia un espacio libre, así que la pose no puede llevarlo a través de una pared. Si aun así uno queda encerrado tras una pared (durante una pelea, por ejemplo), se le saca fuera de la vista en unos 2 segundos.
- **Con mando, la lista de caídos desplegada en la pantalla de bandas ahora se desplaza en el mismo sentido que su barra** (stick a la izquierda mueve la barra a la izquierda).
- **Las guerras de bandas ya no muestran días negativos al cargar una partida anterior.** Las guerras en marcha conservan su progreso en lugar de congelarse hasta que el reloj del juego las alcance. Los eventos del Historial posteriores a la partida cargada muestran "Sin fecha" en lugar de un día futuro, y los Nemesis muertos después de ese punto no cuentan como bajas recientes hasta que llegue su día.

## [1.7.0] - 2026-12-16

### English

#### Added
- **NCPD and Barghest car hunts.** Like Militech in the Badlands, the NCPD (in the city) and Barghest (in Dogtown) can now chase a Nemesis and their crew in by car: both sides race in toward you, bail out nearby and fight, and the survivors drive off afterwards. New settings choose how often a raid is a car hunt instead of a raid on foot: NCPD 5%, Barghest 10%, Militech 100%. The alert reads "...is chasing down ... nearby!".
  - NCPD hunt cars run their lights and sirens on the way in and switch them off when the officers drive away.
  - NCPD officers come in tiers (lighter, regular, tougher, elite) with matching uniforms; Barghest troopers wear their protector look.
- **Vehicular gang wars.** A gang-war skirmish near you can now be a car chase: a Nemesis and their crew drive in with the rival gang's cars on their tail, led by one of the rival's own Nemeses when there is one. New settings for how often: Night City 5%, Dogtown 10%, Badlands 100%.
- **Locals join the fight.** During a raid, hunt, gang-war fight, ambush, bounty fight or stronghold fight (once it turns into combat), nearby NPCs who belong to one of the sides join it: other members of the same gang join their gang, and the local NCPD, Barghest or Militech join against the gang. Only the exact match joins (an NCPD hunt pulls in NCPD, not Militech). Anyone within 50 m of the fight or 20 m of a fighter can join, up to 12 per fight. Gang members who join an ambush or stronghold fight turn on you.
  - After Riders on the Storm, armed Aldecaldos nearby also join against a gang that comes after you.
- **Off-road Militech hunts use Militech Hellhounds** (requires Phantom Liberty).

#### Changed
- **Militech car raids are evenly matched.** Each one picks one size from 4 to 8 for both sides: the gang's Nemesis with two lighter members and the rest regular, against the same number of Militech troopers (two lighter, the rest regular and one tougher lead, elite against a boss). The new NCPD and Barghest car hunts are sized the same way.
- **Militech car raids arrive more reliably.** Militech cars follow their own target car, keep following a gang car that has already arrived until they're within 50 m (no more turning around at roundabouts), only detour when actually stopped, start on the road instead of beside it, and no longer hold the fight up waiting for a stuck car. Gangs can also bring their two-seaters for small crews.
- The CET overlay window is now titled just "Gang Retaliation"; the version is shown inside it, so window managers remember it across updates.

#### Fixed
- Anyone stuck in a flipped or tipped-over car during a car fight is now pulled out beside it.
- A script error that repeated while a save was loading or the game was paused.
- Gang-war fights on foot no longer stall when the two sides spawn out of each other's sight.

### Español

#### Añadido
- **Cacerías en auto de la NCPD y Barghest.** Como Militech en las Badlands, ahora la NCPD (en la ciudad) y Barghest (en Dogtown) pueden perseguir en auto a un Némesis y su banda: ambos bandos llegan a toda velocidad hacia ti, se bajan cerca y pelean, y los supervivientes se van en auto después. Nuevos ajustes eligen con qué frecuencia una redada es una cacería en auto en vez de una redada a pie: NCPD 5%, Barghest 10%, Militech 100%. El aviso dice "...está persiguiendo a ... aquí cerca!".
  - Los autos de la NCPD llegan con luces y sirena, y las apagan cuando los agentes se van.
  - Los agentes de la NCPD vienen por niveles (más ligeros, normales, más duros, élite) con uniformes a juego; los soldados de Barghest llevan su aspecto de protector.
- **Guerras de bandas en auto.** Una escaramuza de guerra de bandas cerca de ti ahora puede ser una persecución en auto: un Némesis y su banda llegan en coche con los autos de la banda rival pisándoles los talones, dirigidos por uno de los Némesis rivales si lo hay. Nuevos ajustes de frecuencia: Night City 5%, Dogtown 10%, Badlands 100%.
- **Los locales se suman a la pelea.** Durante una redada, cacería, pelea de guerra de bandas, emboscada, pelea de recompensa o pelea en un bastión (cuando pasa a combate), los NPC cercanos que pertenecen a uno de los bandos se suman a él: otros miembros de la misma banda se suman a su banda, y la NCPD, Barghest o Militech local se suman contra la banda. Solo se suma la coincidencia exacta (una cacería de la NCPD atrae a la NCPD, no a Militech). Puede sumarse quien esté a menos de 50 m de la pelea o a menos de 20 m de un combatiente, hasta 12 por pelea. Los pandilleros que se suman a una emboscada o a la pelea de un bastión van a por ti.
  - Después de Riders on the Storm, los Aldecaldos armados cercanos también se suman contra una banda que viene a por ti.
- **Las cacerías de Militech fuera de carretera usan Hellhounds de Militech** (requiere Phantom Liberty).

#### Cambiado
- **Las redadas en auto de Militech están igualadas.** Cada una elige un tamaño de 4 a 8 para ambos bandos: el Némesis de la banda con dos miembros más ligeros y el resto normales, contra el mismo número de soldados de Militech (dos más ligeros, el resto normales y un líder más duro, élite contra un Jefe). Las nuevas cacerías en auto de la NCPD y Barghest usan los mismos tamaños.
- **Las redadas en auto de Militech llegan con más fiabilidad.** Los autos de Militech siguen a su propio auto objetivo, siguen a un auto de la banda ya llegado hasta estar a 50 m (ya no dan la vuelta en las rotondas), solo se desvían si están realmente parados, salen sobre la carretera en vez de al lado, y ya no detienen la pelea esperando a un auto atascado. Las bandas también pueden traer sus biplazas para grupos pequeños.
- La ventana de CET ahora se titula solo "Gang Retaliation"; la versión se muestra dentro, así los gestores de ventanas la recuerdan entre actualizaciones.

#### Corregido
- Quien quede atrapado en un auto volcado o tumbado durante una pelea en auto ahora sale junto al auto.
- Un error de script que se repetía mientras cargaba una partida o el juego estaba en pausa.
- Las peleas de guerra de bandas a pie ya no se quedan quietas cuando los dos bandos aparecen sin verse.

## [1.6.9] - 2026-12-15

### English

#### Added
- **Militech raids in the Badlands.** In the Badlands, raids now come from Militech instead of the NCPD, and both sides arrive by car: the gang's cars race in toward you with Militech SUVs right behind, then everyone bails out near you and the fight begins. Wraiths ride Galenas in Rattler paint, Tyger Claws ride green Outlaws, other gangs use their usual cars; anyone who doesn't fit gets out on foot beside a car.
  - Near a road, the convoy starts on the road, lined up along its bends, and meets you on the road; in open country it comes across the open ground. If there's no room for the cars, it's an ordinary raid on foot.
  - Militech sends about one trooper per gang member (5 to 8): a couple of lighter rangers, regular troopers and one tougher trooper, plus an elite heavy when a boss leads the gang. At most two combat androids, and never at the wheel.
  - A car that gets stuck or wanders off is put back on the road behind the gang, out of your sight, so it still joins the fight.
  - When the fight ends, the survivors on both sides get back into their cars and drive off (the gang toward its home turf, Militech back toward the city); whoever can't ride leaves on foot. Each side's cars stay until that side is gone.
  - There's no NCPD reward for helping Militech.

#### Fixed
- **Gang-war and raid members no longer spawn where V can't reach them.** Each member's spot now needs open sky and a short walk to their group, like ambush escorts already did.
- **Events no longer pile up after the game sits in the menu.** Event cooldowns kept counting down while the game was paused, so after a long stop in the menu several events (ambush, skirmish) could come one right after another. Cooldowns now stop while the game is paused, no new events roll in the menu, and the ambush cooldown restarts when a texted ambush actually starts.
- **Compatibility with Disclosed Hidden Gems.** Bounty search-zone pins used the same map-pin type as that mod's stashes, so the two mods' pins could take each other's icon, and each mod's map-filter checkbox also showed and hid the other's pins. Bounty-zone pins now use a pin type only Gang Retaliation uses.
- **The minimap search circle's wanted poster comes back when you stop tracking its bounty.** It used to stay hidden.
- **On the big map, a search area's wanted poster is now in the gig colour** while its bounty isn't tracked, instead of yellow.

### Español

#### Añadido
- **Redadas de Militech en las Badlands.** En las Badlands las redadas ahora vienen de Militech en vez del NCPD, y ambos bandos llegan en auto: los autos de la banda corren hacia ti con las SUV de Militech justo detrás, luego todos se bajan cerca de ti y empieza la pelea. Los Wraiths van en Galenas con la pintura del Rattler, los Tyger Claws en Outlaws verdes, las demás bandas en sus autos de siempre; quien no cabe se baja a pie junto a un auto.
  - Cerca de una carretera, el convoy sale de la carretera, alineado a lo largo de sus curvas, y te encuentra en la carretera; en campo abierto llega por el campo. Si no hay sitio para los autos, es una redada normal a pie.
  - Militech manda más o menos un soldado por cada miembro de la banda (de 5 a 8): un par de rangers ligeros, soldados normales y uno más duro, más un pesado de élite cuando un Jefe dirige la banda. Como mucho dos androides de combate, y nunca al volante.
  - Un auto que se atasca o se desvía vuelve a la carretera detrás de la banda, fuera de tu vista, así que igual se une a la pelea.
  - Al terminar la pelea, los supervivientes de ambos bandos vuelven a sus autos y se van (la banda hacia su territorio, Militech de vuelta hacia la ciudad); quien no puede subir se va a pie. Los autos de cada bando se quedan hasta que ese bando se ha ido.
  - Ayudar a Militech no da recompensa del NCPD.

#### Corregido
- **Los miembros de guerras de pandillas y redadas ya no aparecen donde V no puede llegar.** El lugar de cada miembro ahora necesita cielo abierto y una caminata corta hasta su grupo, como ya pasaba con los escoltas de emboscada.
- **Los eventos ya no se amontonan tras dejar el juego en el menú.** Los tiempos de espera de los eventos seguían corriendo con el juego en pausa, así que tras una parada larga en el menú podían llegar varios eventos (emboscada, escaramuza) uno tras otro. Ahora los tiempos de espera se detienen con el juego en pausa, no se tiran eventos nuevos en el menú, y la espera de emboscada se reinicia cuando la emboscada anunciada empieza de verdad.
- **Compatibilidad con Disclosed Hidden Gems.** Los pines de las zonas de búsqueda de recompensas usaban el mismo tipo de pin de mapa que los alijos de ese mod, así que los pines de ambos mods podían tomar el ícono del otro, y la casilla de filtro del mapa de cada mod también mostraba y ocultaba los pines del otro. Ahora los pines de zona usan un tipo de pin que solo usa Gang Retaliation.
- **El cartel de "se busca" del círculo de búsqueda del minimapa vuelve cuando dejas de seguir su recompensa.** Antes quedaba oculto.
- **En el mapa grande, el cartel de "se busca" de una zona de búsqueda ahora va en el color de los encargos** mientras su recompensa no está seguida, en vez de amarillo.

## [1.6.8] - 2026-12-13

### English

#### Changed
- **Every accepted bounty now gets its own quest, with two steps and its own map marker** (up to 3 at once). Each quest is titled "Bounty: <name>" and describes who posted it.
  - Hunts: "Find <name>" in the marked area, then "Eliminate <name>" once you've actually spotted them (in view within 60 m, or once the fight starts). Until then the marker stays on the middle of the search area; after that it follows them. A load keeps the step.
  - Boss contracts: "Locate the <gang> stronghold", then "Eliminate <name>" once it's located, with the marker on the stronghold (and on the boss once he's there).
  - A bounty quest is only selected when you accept the contract. It no longer takes over your tracked quest when you load a save or finish another quest.
  - On the maps, bounty quests use the gig colour and the wanted-poster icon. The minimap's search circle shows the wanted poster instead of the cyberpsycho icon, and every hunt's search area now gets its wanted poster on the big map. While you track a bounty, the circle's own poster hides so the minimap doesn't show two.
  - In the journal, each bounty quest shows its gang and fixer codex tiles at the bottom, like a gig, and the quest list shows the fixer's face.
  - Bounty quests are named "Bounty: <target>" in the journal, the tracker and the new job / updated / completed popups, and the second step and the boss contract's terms say "Eliminate" (a knockout also collects the bounty).
- **Ambushes, raids, chases and gang skirmishes no longer start inside an accepted hunt's search area** (or within 15 m of it), so nothing else interrupts the hunt.
- **Once a hunt's group is all down, the bodies are cleared when you're 100 m away** (was 250 m). Strongholds are unchanged.
- **Accepted contracts can be abandoned**: hold the new Abandon contract button on the Bounty Board. The contract fails as "Abandoned", frees its slot, and the fixer texts you their own goodbye.

#### Fixed
- **A hunt's search area could jump somewhere else after loading a save.** A saved area now stays where it was.
- **A hunt's wanted poster could vanish from the big map after loading a save.**
- **The NEMESES button (and the Bounty Board when it's set under NEMESES) now takes the next free spot in the Character column** instead of a fixed one, so it no longer lands on another mod's button there.

### Español

#### Cambiado
- **Cada recompensa aceptada ahora tiene su propia misión, con dos pasos y su propio marcador en el mapa** (hasta 3 a la vez). Cada misión se llama "Recompensa: <nombre>" y dice quién la publicó.
  - Cacerías: "Encuentra a <nombre>" en la zona marcada, y luego "Elimina a <nombre>" cuando de verdad lo ves (a la vista a 60 m o menos, o cuando empieza la pelea). Hasta entonces el marcador queda en el centro de la zona de búsqueda; después lo sigue. Cargar una partida conserva el paso.
  - Contratos de Jefe: "Localiza la guarida de los <banda>", y luego "Elimina a <nombre>" cuando está localizada, con el marcador sobre la guarida (y sobre el Jefe cuando está ahí).
  - Una misión de recompensa solo se selecciona al aceptar el contrato. Ya no te quita la misión seguida al cargar una partida o al terminar otra misión.
  - En los mapas, las misiones de recompensa usan el color de gig y el icono del cartel de "se busca". El círculo de búsqueda del minimapa muestra el cartel en lugar del icono de ciberpsicópata, y la zona de cada cacería ahora tiene su cartel en el mapa grande. Mientras sigues una recompensa, el cartel del círculo se oculta para que el minimapa no muestre dos.
  - En el diario, cada misión de recompensa muestra al pie las fichas del códice de su banda y su fixer, como un gig, y la lista de misiones muestra la cara del fixer.
  - Las misiones de recompensa se llaman "Recompensa: <objetivo>" en el diario, el seguimiento y los avisos de trabajo nuevo / actualizado / completado, y el segundo paso y las condiciones del contrato de Jefe dicen "Elimina a" (un noqueo también cobra la recompensa).
- **Las emboscadas, redadas, persecuciones y escaramuzas entre bandas ya no empiezan dentro de la zona de una cacería aceptada** (ni a 15 m de ella), así que nada más interrumpe la cacería.
- **Cuando todo el grupo de una cacería cae, los cuerpos se recogen al alejarte 100 m** (antes 250 m). Las guaridas no cambian.
- **Los contratos aceptados se pueden abandonar**: mantén el nuevo botón Abandonar contrato en el Bounty Board. El contrato falla como "Abandonado", libera su plaza y el fixer te escribe su propia despedida.

#### Corregido
- **La zona de búsqueda de una cacería podía saltar a otro lugar al cargar una partida.** Una zona guardada ahora se queda donde estaba.
- **El cartel de una cacería podía desaparecer del mapa grande al cargar una partida.**
- **El botón NEMESES (y el Bounty Board cuando está debajo de NEMESES) ahora toma el siguiente hueco libre en la columna Personaje** en vez de uno fijo, así que ya no cae encima del botón de otro mod ahí.

## [1.6.7] - 2026-12-13

### English

#### Changed
- No gameplay changes. Release pipeline test: the tagged release is now also uploaded to Nexus Mods automatically.

### Español

#### Cambiado
- Sin cambios de juego. Prueba del sistema de releases: el release con tag ahora también se sube a Nexus Mods automáticamente.

## [1.6.6] - 2026-12-12

### English

#### Fixed
- **A Nemesis stuck in a helmet at promo 2 no longer spams the log and the save.** When no free look existed, the "helmet at promo 2" check re-ran every second, logged the same line and marked the campaign dirty each time (39,000 lines in three days in one report). It now logs and saves only when the look really changes.
- **Fixed a broken file path in `GangRetaliation.archive.xl`** (`gig\all.streamingblock` had an invisible control character), which made ArchiveXL report a patching error.
- **Territory screen shows every district on non-English games.** Regions are placed in columns by their English name, so with another game language every region fell into the last column and the list ran off the screen. Unrecognized regions are now spread over the least-filled column.
- **Fallen Nemeses are listed most recent first**, using the real time of death (it used to be sorted by renown before being reversed).
- **The nameplate size option no longer touches the enemy health bar when set to 1.0**, so it can't override a bar another mod or the game settings turned off.
- **The Bounty Board button no longer lands off-screen or on top of another mod's button in the Journal column.** It now picks the first free slot instead of a fixed spot above the highest visible button, and goes to the top slot when every other button is hidden.
- **A fixed stronghold (Barghest, Voodoo Boys...) that you clear no longer keeps its marker on the map** when the gang has nowhere to move: its intel is reset.
- **The bounty gig is taken down whenever no contract is accepted**, even if the mod lost track of having shown it, so it can no longer linger over another quest.

### Español

#### Corregido
- **Un Nemesis con casco en promo 2 ya no llena el log ni el guardado.** Cuando no había un look libre, el chequeo de "casco con promo 2" se repetía cada segundo, escribía la misma línea y marcaba la campaña como modificada (39.000 líneas en tres días en un reporte). Ahora solo registra y guarda cuando el look realmente cambia.
- **Corregida una ruta rota en `GangRetaliation.archive.xl`** (`gig\all.streamingblock` tenía un carácter de control invisible), que hacía que ArchiveXL informara un error al parchear.
- **La pantalla de Territorio muestra todos los distritos en juegos que no están en inglés.** Las regiones se ubicaban en columnas por su nombre en inglés, así que con otro idioma todas caían en la última columna y la lista se salía de la pantalla. Ahora las regiones no reconocidas se reparten en la columna menos llena.
- **Los Nemesis caídos se listan del más reciente al más viejo**, según la hora real de la muerte (antes se ordenaban por fama y después se invertía).
- **La opción de tamaño de la barra de nombre ya no toca la barra de vida enemiga cuando vale 1.0**, así no pisa una barra que otro mod o los ajustes del juego apagaron.
- **El botón del Bounty Board ya no queda fuera de pantalla ni encima del botón de otro mod en la columna del Journal.** Ahora toma el primer hueco libre en vez de una posición fija sobre el botón visible más alto, y va al hueco superior cuando todos los demás botones están ocultos.
- **Una guarida fija (Barghest, Voodoo Boys...) que limpiás ya no conserva su marca en el mapa** cuando la banda no tiene a dónde mudarse: se reinicia su inteligencia.
- **El encargo del Bounty Board se baja siempre que no hay un contrato aceptado**, aunque el mod haya perdido la cuenta de haberlo mostrado, así que ya no puede quedar activo encima de otra misión.

## [1.6.5] - 2026-12-12

### English

#### Changed
- **LT/RT now page through gangs and fixers on a controller** (NEMESES and the Bounty Board). LB/RB never worked there, since the main menu uses them to switch tabs. A/D still work on keyboard.

#### Fixed
- **A "brain zap" sound played when an encounter ended,** even for enemies already dead or knocked out. Only enemies still fighting you get it now.

### Español

#### Cambiado
- **LT/RT ahora pasan entre bandas y fixers con mando** (NEMESIS y el Bounty Board). LB/RB nunca funcionaron ahí, porque el menú principal los usa para cambiar de pestaña. A/D siguen funcionando con teclado.

#### Corregido
- **Sonaba un "zumbido cerebral" al terminar un encuentro,** incluso por enemigos ya muertos o noqueados. Ahora solo lo reciben los enemigos que siguen peleando con vos.

## [1.6.4] - 2026-12-11

### English

#### Added
- **"Menu button placement" setting.** If another mod's button overlaps ours in the main menu, you can now move the Bounty Board under Nemeses, or put both buttons beside Database.
- **Texts now open what they're about.** While reading a text, press the game's "open journal" key: a fixer's text opens its contract on the Bounty Board, and a Nemesis's text opens them in the NEMESES menu. Works for texts you receive from this version on.

- **Bodies in a car trunk.** Put a knocked-out Nemesis in a car's trunk and they're handed over to the NCPD: held for a few days, then back with a grudge. A dead Nemesis put in a trunk is dead for good, and an ordinary gang member in a trunk counts as dead and can't become a Nemesis. Works after ambushes, raids, skirmishes and at strongholds, and counts for Bounty Board contracts.

- **Blackwall kills are permanent.** A Nemesis killed with Blackwall power (Blackwall quickhacks, the Blackwall takedown) is dead for good, like a beheading: no ripperdoc can bring them back.
- **Knockout message.** Knocking out a Nemesis now says so ("…was knocked out cold. They're in for a doozy of a headache.") instead of the "dead… for now" message.
- **Fleeing gang members run for home.** After a moment of panic they sprint toward their gang's stronghold, or, if home is behind you, toward the nearest gang stronghold that isn't. They take sidewalks and crosswalks where there are any. Follow one and they keep running instead of turning to fight. At a stronghold fight they break for the nearest other stronghold away from you.
- **Car ambushes arrive by road.** The car now starts on a real road out of your sight, in a lane heading your way. Standing near a road counts even when there's no traffic on it, so you'll get more car ambushes there.
- **Car ambush crews get back in their car.** If you break away on foot after they've got out, the ones near the car jump back in and drive to where they last saw you. Lose them first and they search on foot instead. Get in a vehicle and it becomes a car chase.
- **Car ambushes in the Badlands.** Where there's no road nearby, the car starts on open ground and drives straight at you. A car on a road leaves it to come straight at you once it gets close.

#### Fixed
- **Some Nemeses wore clothes that didn't belong to their gang** (a civilian's outfit, or a unique character's look) and could never change them. They now get a normal look from their gang.
- **An ambush escort could spawn inside a wall.** Escorts now spawn in the open, with a clear walk to their leader and on to you.
- **Knocked-out gang members could vanish while V carried them** (after an ambush, raid or skirmish, once V looked away). A body V is carrying now stays until it's put down.
- **NCPD raids failed to start in open areas.** Both sides had to spawn behind a wall from you, so wide-open ground never had a spot. Now any spot you can't see works, and more directions and distances are tried.
- **Skirmishes and raids ran long after one side got away.** Fighters who escaped still counted as standing, so the encounter waited out its full 3 minutes and blocked new ones. It now winds down as soon as a side is dead, knocked out or gone.
- **Enemies downed by lethal weapons counted as knocked out.** The game sometimes leaves an enemy lying on the ground at almost no health after lethal damage; that now counts as a kill. Only a real knockout (non-lethal weapons or takedowns) lets an enemy survive or become a Nemesis.
- **Car ambush crews could get out far away, or not at all for a while.** A car could drive past you and stop down the road, with the crew sitting inside until a timer ran out. The crew now gets out within about 20-35 m of you (earlier the faster the car is going), as soon as the car drives past you or stops near you, or after a few seconds if the car gets stuck.
- **A Nemesis whose ambush was called off could still be standing nearby.** An ambush is no longer called off while its Nemesis is still on the way or in sight, and a called-off Nemesis leaves as soon as you look away.

### Español

#### Añadido
- **Ajuste "Ubicación de los botones del menú".** Si el botón de otro mod se superpone con los nuestros en el menú principal, ahora podés mover Bounty Board debajo de Némesis, o poner ambos botones junto a Base de datos.
- **Los mensajes ahora abren aquello de lo que hablan.** Al leer un mensaje, pulsá la tecla de "abrir diario" del juego: el de un fixer abre su contrato en el Bounty Board, y el de un Némesis lo abre en el menú NEMESIS. Funciona con los mensajes que recibas desde esta versión.

- **Cuerpos en el maletero.** Metés a un Némesis noqueado en el maletero de un coche y queda en manos de la NCPD: detenido unos días, y vuelve con rencor. Un Némesis muerto metido en un maletero queda muerto para siempre, y un pandillero común en un maletero cuenta como muerto y no puede volverse Némesis. Funciona tras emboscadas, redadas, escaramuzas y en guaridas, y cuenta para los contratos del Bounty Board.

- **Las muertes por el Blackwall son definitivas.** Un Némesis muerto con poder del Blackwall (hackeos rápidos del Blackwall, el derribo del Blackwall) muere para siempre, como al decapitarlo: ningún matasanos puede traerlo de vuelta.
- **Mensaje de noqueo.** Noquear a un Némesis ahora lo dice ("…quedó inconsciente. Le espera un dolor de cabeza de campeonato.") en vez del mensaje de "muerto… por ahora".
- **Los pandilleros que huyen corren a casa.** Tras un momento de pánico corren hacia la guarida de su banda, o, si la casa queda detrás tuyo, hacia la guarida de banda más cercana que no lo esté. Van por aceras y cruces peatonales donde los haya. Si seguís a uno, sigue corriendo en vez de darse vuelta a pelear. En una pelea de guarida escapan hacia la otra guarida más cercana lejos de vos.
- **Las emboscadas en coche llegan por la calle.** El coche ahora aparece en una calle real fuera de tu vista, en un carril que va hacia vos. Estar cerca de una calle cuenta aunque no haya tráfico, así que vas a tener más emboscadas en coche ahí.
- **La banda de una emboscada en coche vuelve a subir.** Si te alejás a pie después de que se bajaron, los que están cerca del coche se suben de nuevo y van hasta donde te vieron por última vez. Si los perdés antes, te buscan a pie. Si subís a un vehículo, se vuelve una persecución en coche.
- **Emboscadas en coche en las Badlands.** Donde no hay ninguna calle cerca, el coche aparece en campo abierto y viene directo hacia vos. Un coche que va por una calle la deja para venir directo hacia vos cuando ya está cerca.

#### Corregido
- **Algunos Némesis llevaban ropa que no era de su banda** (la de un civil o la de un personaje único) y nunca podían cambiarla. Ahora reciben un look normal de su banda.
- **Un escolta de emboscada podía aparecer dentro de una pared.** Ahora los escoltas aparecen al aire libre, con camino directo hasta su líder y hasta vos.
- **Los pandilleros noqueados podían desaparecer mientras V los cargaba** (tras una emboscada, redada o escaramuza, al dejar de mirarlos). Un cuerpo que V lleva cargado ahora se queda hasta que lo suelta.
- **Las redadas de la NCPD no arrancaban en zonas abiertas.** Los dos bandos tenían que aparecer detrás de una pared respecto de vos, así que en terreno abierto nunca había sitio. Ahora sirve cualquier punto que no veas, y se prueban más direcciones y distancias.
- **Las escaramuzas y redadas seguían mucho después de que un bando escapara.** Los que escapaban seguían contando como en pie, así que el encuentro esperaba sus 3 minutos completos y bloqueaba nuevos. Ahora termina en cuanto un bando está muerto, noqueado o se fue.
- **Los enemigos derribados con armas letales contaban como noqueados.** A veces el juego deja a un enemigo tirado en el suelo casi sin vida tras daño letal; ahora eso cuenta como una muerte. Solo un noqueo real (armas no letales o derribos) deja que un enemigo sobreviva o se vuelva Némesis.
- **La banda de una emboscada en coche podía bajarse lejos, o tardar en bajarse.** Un coche podía pasarte de largo y detenerse más adelante, con la banda adentro hasta que se acababa un temporizador. Ahora se bajan a unos 20-35 m de vos (más lejos cuanto más rápido va el coche), en cuanto el coche te pasa de largo o se detiene cerca tuyo, o a los pocos segundos si el coche se atasca.
- **Un Némesis cuya emboscada se canceló podía seguir rondando cerca.** Una emboscada ya no se cancela mientras su Némesis sigue en camino o a la vista, y un Némesis cancelado se va en cuanto dejás de mirarlo.

## [1.6.3] - 2026-12-10

### English

#### Changed
- **Lowering "Max Nemeses per gang" now takes effect right away.** Before, a lower max only stopped new Nemeses from appearing and every gang kept its extra members. Now the extra soldiers leave: the ones you haven't met yet go first, then the lowest renown. A soldier you hold a bounty contract on goes last. Bosses and lieutenants never leave (the setting's minimum is 3). You get one rumor per gang ("Rumor: 4 soldiers of the Maelstrom skipped town."), History gets a line for each, and any contract on them closes with "The target skipped town".
- **Nemeses now remember every look they have worn** (first look, chrome upgrades, promotions). The mod doesn't show this itself; the optional **Nemesis Portraits** addon uses it to page through a Nemesis's past looks.
- **Support for the optional Nemesis Portraits addon** (separate download): a portrait of the Nemesis's current look in the NEMESIS menu, which can be expanded and paged through past looks. Gang Retaliation works exactly as before without it.

#### Fixed
- **Gangs could grow past "Max Nemeses per gang".** Nemeses coming back from the dead ignored the limit, and new recruits didn't count knocked-out Nemeses that hadn't been announced yet. A returning Nemesis now waits until their gang has room. **When you update, any gang already over the limit drops its extra soldiers the first time you load** (see above).

### Español

#### Cambiado
- **Bajar "Máximo de Némesis por banda" ahora tiene efecto al instante.** Antes, un máximo más bajo solo impedía que aparecieran Némesis nuevos y cada banda conservaba sus miembros de más. Ahora los soldados de más se van: primero los que todavía no conociste, luego los de menor renombre. Un soldado sobre el que tenés un contrato de recompensa se va el último. Los jefes y tenientes nunca se van (el mínimo del ajuste es 3). Recibís un rumor por banda ("Rumor: 4 soldados de Maelstrom se fueron de la ciudad."), el Historial anota una línea por cada uno, y cualquier contrato sobre ellos se cierra con "El objetivo se fue de la ciudad".
- **Los Némesis ahora recuerdan cada look que llevaron** (primer look, mejoras de cromo, ascensos). El mod no lo muestra por sí mismo; el addon opcional **Nemesis Portraits** lo usa para recorrer los looks anteriores de un Némesis.
- **Soporte para el addon opcional Nemesis Portraits** (descarga aparte): un retrato del look actual del Némesis en el menú NEMESIS, que se puede ampliar y recorrer por looks anteriores. Gang Retaliation funciona exactamente igual sin él.

#### Corregido
- **Las bandas podían superar el "Máximo de Némesis por banda".** Los Némesis que volvían de la muerte ignoraban el límite, y los reclutas nuevos no contaban a los Némesis noqueados que todavía no se habían anunciado. Ahora un Némesis que vuelve espera a que su banda tenga lugar. **Al actualizar, toda banda que ya esté por encima del límite pierde sus soldados de más la primera vez que cargues** (ver arriba).

## [1.6.2] - 2026-12-08

### English

#### Fixed
- **Beheading a downed Nemesis now always kills them for good.** Decapitating a knocked-out Nemesis only counted if it happened within the corpse window (30 seconds by default) after they went down. An unconscious body stays on the ground much longer, so a later beheading was ignored and the Nemesis came back. Now it makes the death permanent ("For good this time") as long as the body is still there.
- **Fixed a script compile error on some setups** ("Spawner.reds: can't coerce 'Void' into 'Bool'") that stopped every redscript mod from loading. The Distract Enemies hook on the scanner highlight no longer depends on what that game function returns, which another mod or a different game build can change. Thanks to LackOfCreativiT (Nexus) for the report.

### Español

#### Corregido
- **Decapitar a un Némesis derribado ahora siempre lo mata para siempre.** Decapitar a un Némesis inconsciente solo contaba si pasaba dentro de la ventana de cadáver (30 segundos por defecto) después de que cayera. Un cuerpo inconsciente queda en el suelo mucho más tiempo, así que una decapitación posterior se ignoraba y el Némesis volvía. Ahora la muerte pasa a ser permanente ("Esta vez de verdad") mientras el cuerpo siga ahí.
- **Corregido un error de compilación de scripts en algunas instalaciones** ("Spawner.reds: can't coerce 'Void' into 'Bool'") que impedía cargar todos los mods de redscript. El enganche de Distraer enemigos en el resaltado del escáner ya no depende de lo que devuelve esa función del juego, que otro mod o una versión distinta del juego pueden cambiar. Gracias a LackOfCreativiT (Nexus) por el aviso.

## [1.6.1] - 2026-12-07

### English

#### Changed
- **A bounty lost because someone else took the target down is offered again the next day.** If the Nemesis is still alive, free and eligible, the same fixer re-offers the contract once (not for contracts that simply ran out of time).

#### Fixed
- **Bounty search zones no longer jump or vanish while you travel to them.** A zone that the path check called unreachable from far away (700 m or more, navmesh not loaded yet) was discarded and re-rolled to a new spot 1-2 km away. The reachability check now only runs once you are within 80 m, an unreachable verdict from afar keeps the zone, and the target is placed at a reachable point of the circle when the hunt starts. Thanks to Jameegi (Nexus) for the report.
- **Upgrading a Boss weapon at the vanilla crafting bench (UPGRADES tab) now raises its quality and base stats**, like any iconic weapon, without touching its elemental damage. Elemental damage still scales only with the Arsenal tab levels. Boss weapons from older saves are normalized on load.
- **A downed bounty target no longer reads "Murder X".** While the target of an accepted contract is knocked out but the contract is still open (for example a Boss contract downed outside the lair), the gig objective reads "Finish off the Lieutenant" (or Soldier/Boss) and goes back to normal if the contract resets.
- **Killing a Nemesis in the same instant it goes down is credited to you** when no other actor's hit is on record.
- **Knocking a Nemesis out with quickhacks now counts as your kill.** Memory Wipe + Reboot Optics + Sonic Shock (or any hack combo that drops the target without a weapon hit) used to log the Nemesis as "died under unknown circumstances": the bounty was not paid ("Someone else got there first") and a Boss gave no weapon. A knockout with no hit from the NCPD or another gang on record is now attributed to you; NCPD and gang kills are unchanged. Thanks to Aephiex (Nexus) for the report.
- **Bounty contracts now close when the target dies to someone else.** If the NCPD, another gang or an accident killed the Nemesis of an offered or accepted contract, the contract stayed open (and the search zone and gig stayed up) until the deadline ran out. The roster is now checked every tick: the contract fails right away with "Someone else got there first", the zone and gig come down and the open-contract slot is freed. Thanks to jonj2 (Nexus) for the report.

### Español

#### Cambiado
- **Un contrato perdido porque a otro le derribaron al objetivo se vuelve a ofrecer al día siguiente.** Si el Nemesis sigue vivo, libre y elegible, el mismo fixer lo ofrece una sola vez más (no aplica a los contratos que vencieron por plazo).

#### Corregido
- **Las zonas de búsqueda del Bounty ya no saltan ni desaparecen mientras viajás hacia ellas.** Una zona que el chequeo de camino daba por inalcanzable desde lejos (700 m o más, con el navmesh sin cargar) se descartaba y se sorteaba en otro punto a 1-2 km. Ahora el chequeo de alcance solo corre cuando estás a menos de 80 m, un veredicto de inalcanzable desde lejos conserva la zona, y el objetivo se ubica en un punto alcanzable del círculo cuando empieza la caza. Gracias a Jameegi (Nexus) por el reporte.
- **Mejorar un arma de Jefe en la mesa de crafteo del juego (pestaña MEJORAS) ahora sube su calidad y sus estadísticas base**, como cualquier arma icónica, sin tocar su daño elemental. El daño elemental sigue subiendo solo con los niveles de la pestaña Arsenal. Las armas de Jefe de partidas viejas se normalizan al cargar.
- **Un objetivo derribado ya no dice "Asesinar a X".** Mientras el objetivo de un contrato aceptado está inconsciente pero el contrato sigue abierto (por ejemplo un contrato de Jefe derribado fuera de la guarida), el objetivo del encargo dice "Remata al Teniente" (o Soldado/Jefe) y vuelve al texto normal si el contrato se reinicia.
- **Matar a un Nemesis en el mismo instante en que cae se te acredita a ti** cuando no hay ningún golpe de otro actor registrado.
- **Dejar inconsciente a un Nemesis con quickhacks ahora cuenta como tu baja.** Memory Wipe + Reboot Optics + Sonic Shock (o cualquier combo de hacks que lo derribe sin golpe de arma) registraba al Nemesis como "murió en circunstancias desconocidas": no se pagaba el contrato ("Alguien se te adelantó") y un Jefe no daba el arma. Ahora un derribo sin golpe registrado de la NCPD u otra banda se atribuye a V; las muertes de la NCPD y otras bandas siguen igual. Gracias a Aephiex (Nexus) por el reporte.
- **Los contratos del Bounty Board ahora se cierran cuando al objetivo lo mata otro.** Si la NCPD, otra banda o un accidente mataba al Nemesis de un contrato ofrecido o aceptado, el contrato seguía abierto (con la zona de búsqueda y el gig activos) hasta que vencía el plazo. Ahora se revisa la lista en cada tick: el contrato falla en el acto con "Alguien se te adelantó", bajan la zona y el gig y se libera el cupo de contratos abiertos. Gracias a jonj2 (Nexus) por el reporte.

## [1.6.0] - 2026-12-07

### English

#### Added
- **Stronghold guards now behave like a real base.** Guards start out calm, standing around in real idle poses: checking weapons, smoking, on the phone, sitting or kneeling, or walking short patrols. Netrunners work on tablets and leaders relax. Guards only turn hostile once they actually notice you: they see you, you hit them, or a teammate right next to them raises the alarm.
- **Stealth at strongholds.**
  - Break contact (hide, or get about 50 m from the base) and guards look around for 10 seconds, then walk back to their posts and settle in again.
  - A guard you actually shot takes it personally and keeps after you until you're 50 m from *them*.
  - Bodies get found and searched for, and hiding works.
  - Get 150 m away and the stronghold resets. Anyone still standing is first promoted, knocked out or recorded as having held you off.
  - Strongholds appear 120 m away, on foot or driving, so you don't roll up on an empty base.
  - Running isn't a clean escape: guards already out chasing you keep chasing after the reset, and a new ambush can find you on the way. Guards still fighting back at the base give up.
- **Quickhacks work on idle guards.**
  - **Bait** pulls a guard out of its pose to investigate.
  - **Distract Enemies** sends the guard that's highlighted while you aim over to the device, then back to its post.
  - Any quickhack being uploaded on a guard breaks its pose.
- **Hand-picked stronghold locations.** 153 curated sites replace the old automatic list.
  - A gang can set up in neighborhoods it actually controls.
  - Sites tied to a gig, quest or cyberpsycho are never used until you've completed that content, so a stronghold can't get in its way.
  - Sites tied to a minor activity belong to that activity's gang, and open to other gangs once you've completed it.
  - Dogtown sites need Phantom Liberty.
- **Strongholds move if left alone.** After 5 in-game days at 100% intel without a visit, the gang moves and its intel resets. You get a text the day before.
- **Rank icons over Nemeses.** Each Nemesis shows an icon for their rank above their head: a soldier icon, lieutenant chevrons, or three skulls for a boss. They now appear for every Nemesis, including ones that spawn right next to you (raids, ambushes, gang events, loading a save next to a stronghold), where the old skull never showed up.
- Survivors at their own stronghold "held you off" instead of "escaped", and earn more renown for it (+2 the first time, +3 after that).
- **Car chases.** Driving no longer keeps the gangs away: a gang car spawns behind you or from a side street (never in front of you, never on an overpass), already hostile, and gives chase. Get out and they get out too; get back in and they remount. Lose them and they "were evaded, but they vow to get you next time". A gang car coming for you also turns into a chase if you get into a vehicle before they get out.
- **Gang cars act like a crew.**
  - Get into a vehicle and they run back to their car: passengers board first, and the driver follows within a few seconds.
  - If the driver dies or is knocked out, someone else takes the wheel and the body is pulled out.
  - If you run off on foot, they only drive after you if they actually saw you, and only to where they last saw you. Then they get out and search.
- **Hiding pays off.** Break contact for 30 seconds and an ambush or chase ends. A Nemesis who saw you "chased you off"; one who never found you (never saw you, never got within 10 m, never traded a hit with you) "called off the ambush" and gets no promotion or renown for it. A badly hurt crew member who makes it out can become a new Nemesis who "ran you out of town".
- **Every gang texts from its own contact.** Threats and return texts now arrive from 6th Street Patriots, The Animals, Barghest Peacekeeping Force, Maelstrom motherfucker, Scavengers, Tyger Claw Dynasty, Valentino Familia, DA V00D00 B0Y5 or Wraith Brotherhood, each in its own thread.
- **Each gang fields its own fighters.** Ordinary members, Nemeses, promotions and recruits now come from Gang Retaliation's own roster of 238 gang fighters, each wearing a real look of its gang. Rank makes a fighter tougher: soldiers are Rare, lieutenants Elite, and bosses Elite with 50% more health, better aim and more resistance to quickhacks.
- **Nemesis looks change with their story.** A Nemesis keeps its face. It only gains chrome by losing a limb or coming back from the dead, and takes its helmet off when promoted to lieutenant. Barghest Nemeses move up through their gear sets instead.
- **Strongholds have a standing crew.** Each gang keeps 20 guards. The dead are replaced by recruits 1-2 days later, and survivors move with the gang. At most 5 Nemeses stand guard (a boss, a lieutenant and 3 soldiers, or 2 lieutenants and 3 soldiers), and a Nemesis who just fled or was knocked out sits out for a day, so you can't farm one by leaving and coming back.
- **Every gang talks like itself.** Each gang has its own 12 threats and 5 return texts, written in its own voice (English and Spanish).
- A Nemesis downed near their own gang's stronghold carries eddies instead of an intel shard: 500-1,000 for a soldier, 1,500-2,500 for a lieutenant, 4,000-6,000 for a boss.
- A "Gang Retaliation Event Log" debug setting: saves the debug messages to a file without showing the on-screen panel, for bug reports.

#### Changed
- A stronghold falls once all of its Nemeses are down; you no longer have to hunt every last regular member. Regular members left standing after that aren't promoted, unless they actually fled.
- Gang territory is now stored by the mod's native scripts instead of Lua, which is faster and saved per campaign. Existing saves are converted automatically the first time you load them.
- Ambush and raid districts were reviewed: 47 districts and a number of named interiors (Konpeki Plaza, some Arasaka Tower floors, apartments, clinics and the like) are excluded, and Corpo Plaza, Downtown, City Center and North Badlands have half the usual chance.
- Ambushes now wait up to 5 minutes (was 3) before giving up, so hiding is a real option, and ambushers no longer magically know where you are once you've slipped away.
- Ambush cars arrive mostly from ahead or behind and face you.
- Fleeing gang members, Nemeses included, now actually run away instead of vanishing, and keep running until they're really gone: 200 m away, or out of sight for 5 seconds past 40 m. Only then do you get the "fled" or "escaped" message, and a fleeing Nemesis keeps its boss health bar until then. Badly hurt survivors who still have both legs walk away the same way.
- The last man standing can flee even when you're in your car, and a passenger gets out of the car to run. Only a driver stays put.
- Badly hurt survivors of an ambush, chase, raid or gang war are judged when the whole encounter ends, not the moment you leave combat.
- Nemesis texts are signed with the Nemesis's name and nickname, both in the notification and in the phone thread, and the signature stays after reloading.
- A full phone thread now only drops its oldest message instead of clearing the whole thread.
- Escorts, stronghold guards, raiders and gang war fighters spawn at least 1 m apart when there's room.
- A bounty target now spawns right at its hidden hunt point inside the search circle (within 2 m), with its escorts around it.
- An alerted guard that isn't fighting investigates for up to 10 seconds, and a guard that can't reach its post picks a new one nearby.
- Reaching 100% intel shows a single notification: "{gang} Stronghold Located."
- The fallen list on the GANGS screen shows the most recent first.
- **Stronghold guards are smarter about what they see.**
  - A guard needs a clear line of sight to spot you, and only a guard that actually goes into combat (the red "!") counts as having noticed you.
  - A guard who's been fighting you for 3 seconds alerts the squad: teammates within 2 m join in, and those up to 30 m away go search where you were last seen.
  - A guard who loses you walks back to his post after 10 seconds (20 if the squad pulled him in). A guard you shot hunts you until you're 50 m from him.
  - The boss stays within 30 m of the stronghold's center and lieutenants within 50 m.
  - Bosses fight cautiously, lieutenants defensively, and Nemesis soldiers in a balanced style.
- **Ambushes.** On foot near moving traffic, an ambush always comes by car; elsewhere the chance is 20% (was 40%). Ambush cars spawn 50-80 m away so they actually reach you.
- Ambushes, chases, raids and reinforcements bring a Nemesis soldier 80% of the time and a lieutenant 20%. Bosses only appear at their stronghold.
- No intel shard drops from gang members killed within 100 m of their own gang's stronghold. Near another gang's stronghold, shards drop as usual.
- Gang members the game spawned (not just the mod's own) who get away are now gone for good and count as having escaped. A fleer who gets stuck cowers instead of fighting on, and a maimed fighter who drops his weapon runs at once.
- The rank health settings now apply on top of each rank's own toughness. Their saved values are reset to 1 once.

#### Fixed
- Only the boss appearing at some strongholds (cramped sites such as garages).
- Voodoo Boys strongholds having no guards.
- Ambushes and strongholds that never ended with no enemies left, and vehicle ambushes whose crew got out far away and were never found.
- Gang war fighters spawning inside objects.
- Hurt gang war fighters being forced to flee the moment you left combat.
- Bounties whose target was already dead or gone (for example after loading an older save) staying open forever. They now fail on load: "The target skipped town."
- Encounters being built for gangs the mod doesn't track (for example, the Aldecados).
- Nemeses with a female body getting male names.
- A body removed from the world dropping its loot bag without the intel shard.
- History and Gang History detail timelines now open scrolled to the top.
- Non-damaging quickhacks (Memory Wipe, Reboot Optics, Sonic Shock and the like) now count as V's work: a Nemesis who drops within 10 seconds of anything V did to them is credited to V instead of dying "in unclear circumstances". Stealth still doesn't create or promote Nemeses who never saw you.
- A bounty contract failing with "Someone else got there first" when you took part in bringing the target down.
- Ambushes, threat texts, car chases, war fights and police raids starting in the game's Safe zones, even ones where you can draw a weapon.

### Español

#### Añadido
- **Los guardias de las guaridas ahora se comportan como una base de verdad.** Los guardias empiezan tranquilos, en poses reales: revisando el arma, fumando, con el teléfono, sentados o arrodillados, o haciendo rondas cortas. Los netrunners trabajan con tablets y los jefes se relajan. Solo se ponen hostiles cuando realmente te notan: te ven, los golpeás, o un compañero que tienen al lado da la alarma.
- **Sigilo en las guaridas.**
  - Si cortás el contacto (te escondés o te alejás unos 50 m de la base), los guardias miran alrededor durante 10 segundos, después vuelven a sus puestos y retoman su pose.
  - Un guardia al que le disparaste se lo toma como algo personal y te sigue hasta que estés a 50 m de *él*.
  - Encuentran los cuerpos y salen a buscarte, y esconderte funciona.
  - Si te alejás 150 m, la guarida se reinicia. Antes, quien siga en pie es ascendido, queda inconsciente o queda registrado como que te hizo frente.
  - Las guaridas aparecen a 120 m, a pie o manejando, así no llegás a una base vacía.
  - Huir no es una salida limpia: los guardias que ya salieron a perseguirte siguen persiguiéndote después del reinicio, y una nueva emboscada puede encontrarte en el camino. Los que siguen peleando en la base se rinden.
- **Los hackeos rápidos funcionan con los guardias en pose.**
  - **Señuelo** (Bait) saca al guardia de su pose para investigar.
  - **Distraer enemigos** (Distract Enemies) manda al guardia que se resalta mientras apuntás hasta el dispositivo, y después lo devuelve a su puesto.
  - Cualquier hackeo rápido que se esté cargando sobre un guardia rompe su pose.
- **Ubicaciones de guaridas elegidas a mano.** 153 sitios seleccionados reemplazan la vieja lista automática.
  - Una pandilla puede instalarse en los barrios que realmente controla.
  - Los sitios ligados a un encargo, misión o ciberpsicópata no se usan hasta que completes ese contenido, así una guarida no se interpone.
  - Los sitios ligados a una actividad menor son de la pandilla de esa actividad, y se abren a otras pandillas una vez que la completaste.
  - Los sitios de Dogtown requieren Phantom Liberty.
- **Las guaridas se mudan si no las visitás.** Tras 5 días de juego con 100% de intel sin visitarla, la pandilla se muda y su intel vuelve a cero. Recibís un mensaje el día anterior.
- **Íconos de rango sobre los Némesis.** Cada Némesis muestra sobre la cabeza un ícono de su rango: un ícono de soldado, galones de teniente, o tres calaveras para un jefe. Ahora aparecen para todos los Némesis, incluidos los que aparecen justo al lado tuyo (redadas, emboscadas, eventos de pandilla, al cargar una partida junto a una guarida), donde la vieja calavera nunca se veía.
- Los sobrevivientes en su propia guarida "te hicieron frente" en vez de "escaparon", y ganan más renombre por eso (+2 la primera vez, +3 después).
- **Persecuciones en auto.** Manejar ya no frena a las pandillas: un auto de pandilla aparece detrás tuyo o desde una calle lateral (nunca adelante, nunca en un paso elevado), ya hostil, y te persigue. Si te bajás, ellos también se bajan; si volvés a subir, vuelven a montar. Si los perdés, "fue esquivado, pero jura atraparte la próxima vez". Un auto de pandilla que viene por vos también pasa a perseguirte si te subís a un vehículo antes de que se bajen.
- **Los autos de pandilla actúan como una tripulación.**
  - Si te subís a un vehículo, corren de vuelta a su auto: primero suben los pasajeros, y el conductor los sigue en pocos segundos.
  - Si el conductor muere o queda inconsciente, otro toma el volante y sacan el cuerpo.
  - Si te vas a pie, solo te siguen con el auto si realmente te vieron, y solo hasta donde te vieron por última vez. Ahí se bajan y te buscan.
- **Esconderse rinde.** Si cortás el contacto 30 segundos, la emboscada o persecución termina. Un Némesis que te vio "te hizo huir"; uno que nunca te encontró (nunca te vio, nunca estuvo a menos de 10 m, nunca intercambió un golpe con vos) "canceló la emboscada" y no gana ascenso ni renombre por eso. Un tripulante muy herido que logra salir puede convertirse en un Némesis nuevo que "te echó de la ciudad".
- **Cada pandilla escribe desde su propio contacto.** Las amenazas y los mensajes de regreso ahora llegan de 6th Street Patriots, The Animals, Barghest Peacekeeping Force, Maelstrom motherfucker, Scavengers, Tyger Claw Dynasty, Valentino Familia, DA V00D00 B0Y5 o Wraith Brotherhood, cada uno en su propio hilo.
- **Cada pandilla tiene sus propios combatientes.** Los miembros comunes, los Némesis, los ascensos y los reclutas ahora salen de la plantilla propia de Gang Retaliation, con 238 combatientes de pandilla, cada uno con un aspecto real de su pandilla. El rango los hace más duros: los soldados son Raros, los tenientes Élite, y los jefes Élite con 50% más de vida, mejor puntería y más resistencia a los hackeos rápidos.
- **El aspecto de los Némesis cambia con su historia.** Un Némesis conserva su cara. Solo gana cromo al perder un miembro o al volver de la muerte, y se saca el casco cuando lo ascienden a teniente. Los Némesis de Barghest, en cambio, suben por sus juegos de equipo.
- **Las guaridas tienen una tripulación fija.** Cada pandilla tiene 20 guardias. Los muertos se reemplazan con reclutas 1-2 días después, y los sobrevivientes se mudan con la pandilla. Como mucho 5 Némesis montan guardia (un jefe, un teniente y 3 soldados, o 2 tenientes y 3 soldados), y un Némesis que acaba de huir o quedó inconsciente descansa un día, así no podés irte y volver para aprovecharte.
- **Cada pandilla habla a su manera.** Cada una tiene sus propias 12 amenazas y 5 mensajes de regreso, escritos con su propia voz (inglés y español).
- Un Némesis derribado cerca de la guarida de su propia pandilla lleva eddies en vez de un fragmento de intel: 500-1.000 un soldado, 1.500-2.500 un teniente, 4.000-6.000 un jefe.
- Un ajuste de depuración "Registro de eventos de Gang Retaliation": guarda los mensajes de depuración en un archivo sin mostrar el panel en pantalla, para reportar errores.

#### Cambiado
- Una guarida cae cuando caen todos sus Némesis; ya no hace falta cazar hasta el último miembro común. Los miembros comunes que queden en pie después de eso no son ascendidos, salvo que realmente hayan huido.
- El territorio de las pandillas ahora lo guardan los scripts nativos del mod en vez de Lua, que es más rápido y se guarda por campaña. Las partidas existentes se convierten automáticamente la primera vez que las cargás.
- Se revisaron los distritos para emboscadas y redadas: quedan excluidos 47 distritos y varios interiores con nombre (Konpeki Plaza, algunos pisos de la Torre Arasaka, departamentos, clínicas y similares), y Corpo Plaza, Downtown, City Center y North Badlands tienen la mitad de la probabilidad habitual.
- Las emboscadas ahora esperan hasta 5 minutos (antes 3) antes de rendirse, así que esconderse es una opción real, y los emboscadores ya no saben mágicamente dónde estás una vez que te escabulliste.
- Los autos de emboscada llegan casi siempre desde adelante o desde atrás, y de frente a vos.
- Los pandilleros que huyen, Némesis incluidos, ahora corren de verdad en vez de desaparecer, y siguen corriendo hasta que realmente se van: a 200 m, o 5 segundos fuera de vista pasados los 40 m. Recién ahí llega el mensaje de "huyó" o "escapó", y un Némesis que huye mantiene su barra de vida de jefe hasta entonces. Los sobrevivientes muy heridos que todavía tienen las dos piernas se alejan caminando de la misma forma.
- El último en pie puede huir aunque estés en tu auto, y un pasajero se baja del auto para correr. Solo el conductor se queda.
- Los sobrevivientes muy heridos de una emboscada, persecución, redada o guerra de pandillas se evalúan cuando termina todo el encuentro, no en el momento en que salís del combate.
- Los mensajes de los Némesis llegan firmados con el nombre y el apodo del Némesis, tanto en la notificación como en el hilo del teléfono, y la firma se conserva al recargar.
- Un hilo del teléfono lleno ahora solo descarta su mensaje más viejo en vez de vaciar todo el hilo.
- Escoltas, guardias de guaridas, asaltantes y combatientes de guerras de pandillas aparecen al menos a 1 m entre sí cuando hay lugar.
- El objetivo de una recompensa ahora aparece justo en su punto de caza oculto dentro del círculo de búsqueda (a menos de 2 m), con sus escoltas alrededor.
- Un guardia alertado que no está peleando investiga hasta 10 segundos, y un guardia que no puede llegar a su puesto elige uno nuevo cerca.
- Llegar al 100% de intel muestra una sola notificación: "Guarida de {gang} Localizada."
- La lista de caídos en la pantalla PANDILLAS muestra primero los más recientes.
- **Los guardias de las guaridas son más listos con lo que ven.**
  - Un guardia necesita una línea de visión despejada para verte, y solo cuenta como que te notó el guardia que realmente entra en combate (el "!" rojo).
  - Un guardia que lleva 3 segundos peleando con vos alerta al grupo: los compañeros a menos de 2 m se suman, y los que están hasta a 30 m van a buscar donde te vieron por última vez.
  - Un guardia que te pierde vuelve a su puesto después de 10 segundos (20 si lo sumó el grupo). Un guardia al que le disparaste te busca hasta que estés a 50 m de él.
  - El jefe no se aleja más de 30 m del centro de la guarida, y los tenientes no más de 50 m.
  - Los jefes pelean con cautela, los tenientes a la defensiva, y los soldados Némesis de forma equilibrada.
- **Emboscadas.** A pie cerca del tráfico en movimiento, una emboscada siempre llega en auto; en otros lugares la probabilidad es 20% (antes 40%). Los autos de emboscada aparecen a 50-80 m para que realmente te alcancen.
- Las emboscadas, persecuciones, redadas y refuerzos traen un soldado Némesis el 80% de las veces y un teniente el 20%. Los jefes solo aparecen en su guarida.
- Los pandilleros que mueren a menos de 100 m de la guarida de su propia pandilla no sueltan fragmentos de intel. Cerca de la guarida de otra pandilla, los fragmentos caen como siempre.
- Los pandilleros que generó el juego (no solo los del mod) y que logran escapar ahora desaparecen del todo y cuentan como que escaparon. Un fugitivo que se traba se acobarda en vez de seguir peleando, y un combatiente mutilado que suelta el arma sale corriendo enseguida.
- Los ajustes de vida por rango ahora se aplican sobre la dureza propia de cada rango. Sus valores guardados vuelven a 1 una vez.

#### Arreglado
- Solo aparecía el jefe en algunas guaridas (sitios estrechos, como garajes).
- Las guaridas de los Voodoo Boys no tenían guardias.
- Emboscadas y guaridas que nunca terminaban sin enemigos en pie, y emboscadas en vehículo cuya tripulación se bajaba lejos y nunca se encontraba.
- Combatientes de las guerras de pandillas que aparecían dentro de objetos.
- Combatientes heridos de las guerras de pandillas obligados a huir en cuanto salías del combate.
- Recompensas cuyo objetivo ya estaba muerto o ya no existía (por ejemplo, al cargar una partida anterior) que quedaban abiertas para siempre. Ahora fallan al cargar: "El objetivo se fue de la ciudad."
- Encuentros que se armaban para pandillas que el mod no sigue (por ejemplo, los Aldecados).
- Némesis con cuerpo femenino que recibían nombres masculinos.
- Un cuerpo retirado del mundo que dejaba su bolsa de botín sin el fragmento de intel.
- Las líneas de tiempo de Historial e Historial de Pandilla ahora se abren desplazadas hasta arriba.
- Los quickhacks sin daño (Memory Wipe, Reboot Optics, Sonic Shock y similares) ahora cuentan como obra de V: un Némesis que cae dentro de los 10 segundos de cualquier cosa que V le hizo se atribuye a V en vez de morir "en circunstancias poco claras". El sigilo sigue sin crear ni ascender Némesis que nunca te vieron.
- Un contrato de recompensa que fallaba con "Alguien se te adelantó" cuando participaste en derribar al objetivo.
- Emboscadas, textos de amenaza, persecuciones, peleas de guerra y redadas policiales que empezaban en las Zonas Seguras del juego, aunque ahí se puedan sacar armas.

## [1.5.6] - 2026-11-23

### English

#### Fixed
- Boss weapons stored in your stash now show in the ARSENAL (marked IN THE STASH; open and close the stash once to register them). Take them out to use them in Augment.
- Hunt zones no longer land underground: the hunt point is checked against the surface (a point with a floor or structure more than 6 m above it is discarded and another is picked; if the ground isn't loaded yet, it is checked again when you get within 200 m), and the pin and the target appear at surface level.
- The GANG RETALIATION map filter checkbox now actually controls the bounty search-zone circle: it used to share a marker variant with a lot of unrelated game mappins, so (un)checking it did nothing to the circle, and unchecking every box could still leave other mods' pins hidden.
- History and Gang History now list events newest first, with no redundant trailing "Now" line (the GANGS panel already shows the current day at the top).
- Raids near V now only target a gang that actually has a foothold in your current district - a Barghest raid in Dogtown can no longer come after, say, a Maelstrom Nemesis with no presence there. The Wraiths' Badlands territory is wired into this too, for a verified list of real neighborhoods now shown in Territory (grouped as **Eastern Badlands**: Red Peaks, Rocky Ridge, Sierra Sonora, Vasquez Pass; and **Southern Badlands**: Biotechnica Flats, Jackson Plains, Laguna Bend, Las Palapas Motel, Poppy Farm) - the vanilla game never gave any Badlands district gang-affiliation data the way it does the city districts, so this is wired in directly.
- Vehicle ambushes no longer spawn a car somewhere with no real road (a rooftop, for instance) when there's no traffic nearby to anchor the spawn to - falls back to an on-foot ambush instead, except in the Badlands, which is open enough that a car ambush is placed there anyway.
- Intel Shards picked up off a downed gang member could end up stuck in your inventory instead of vanishing on pickup like they should; a periodic check now clears out any that slip through.
- A fleeing NPC (Nemesis or not) could finish playing out their initial "run away" reaction and then just stand frozen in place instead of continuing to flee; that reaction now gets periodically refreshed so they keep running until they actually lose you or are caught.
- A Nemesis knocked out or killed right as an NCPD/Barghest raid ends could still get the "shot their way out" escape rumor instead of being recorded as your kill - the raid-end check now accounts for a death still waiting out its decapitation-confirmation window.

#### Changed
- Contracts are paid on any takedown by you (knockout or kill). The old "make sure they don't come back" condition is gone. Boss contracts still need the Boss to fall inside their stronghold.

#### Added
- **Bounty Board.** New button under JOURNAL. Fixers put a price on Nemeses who know you; take them down meeting the contract to get paid, with bonuses for exploiting their weaknesses.
- Fixers send Bounty Board news by SMS (new setting **Bounty Board notices by SMS**, on by default; off shows a short on-screen notice).
- Bounty Board SMS now stay in your phone: they arrive in a **Bounty Board** thread inside the real fixer's contact (Padre, Regina Jones, Wakako Okada, Dakota Smith, Mr. Hands, Rogue, El Capitán). Fixers you haven't met yet write from a **Bounty Board** contact. The details of each contract are on the Bounty Board.
- **Search zone.** Accept a contract and the fixer marks a search zone of about 70-80 m around where the target was seen: a circle on your minimap and the journal job with its GPS route on the map. Walk into the circle and the target shows up with 2 or 3 escorts; walk away (over 250 m, out of combat) and they leave, coming back when you return. The zone goes away when the contract is paid, failed or runs out. Contracts accepted before this update get their zone too.
- **Boss contracts.** Rare contracts (about 12% a day, one at a time) on a gang's Boss, who must die **inside their stronghold**: taking them down anywhere else leaves the job open. The zone is a wide circle (400 m, 250 m once you have 50% intel on that gang) somewhere around the stronghold without giving it away, and it follows the stronghold if the gang moves. If you already located the stronghold there is no circle: it's on your map. Bosses no longer show up in regular contracts.
- Bounty Board contracts arrive as **offers**: open the contract and press **ACCEPT CONTRACT** (or F) to take it. Up to 3 accepted contracts and 3 pending offers at a time. Only accepted contracts pay: take down the target of an offer you never accepted and the contract is lost. Offers expire like contracts.
- Contracts also pay **XP** (Soldier 350, Lieutenant 650, Boss 1,000, +50 per escape, up to +250) and some **Street Cred**.
- Intel Shards also reveal a hidden trait of one of the gang's Nemeses, highest rank first.
- The scanner shows a Nemesis's traits in their own TRAITS section.
- Every Nemesis who goes down, knocked out or killed, now carries an Intel Shard.
- A rare surprise from Rogue: once in a while one of her contracts comes marked **SPECIAL**. Complete every optional objective on it and she has something for you.
- **History merged into the GANGS screen.** The standalone Gang Retaliation History add-on's screen is replaced by two new sub-tabs on the GANGS detail panel: **History** (a selected Nemesis's own events) and **Gang History** (every event tagged to their whole gang). If you had the old add-on installed, its log is migrated into this mod automatically the first time you load with this version - nothing to do by hand. A **Reset History Import** debug button (CET window, next to Clear Log) retries that migration on demand, for anyone who runs into trouble.
- History and Information now show a bounty badge on a Nemesis with an open contract; clicking it jumps straight to that contract in the Bounty Board.
- GANGS and Bounty Board each have a button next to their own title to jump straight to the other one.
- **Clear Log** debug button (CET overlay window, next to "Clear campaign"): permanently deletes the active campaign's history. Does not touch other campaigns' saved history.
- The CET overlay window title now shows the installed version.

### Español

#### Arreglado
- Las armas de Jefe que guardas en el alijo ahora aparecen en el ARSENAL (marcadas EN EL ALIJO; abre y cierra el alijo una vez para registrarlas). Sácalas del alijo para usarlas en el Aumento.
- Las zonas de caza ya no quedan bajo tierra: el punto de caza se comprueba contra la superficie (si encima hay un piso o una estructura a más de 6 m, se descarta y se elige otro; si el suelo todavía no cargó, se vuelve a comprobar cuando estés a menos de 200 m), y el pin y el objetivo aparecen a nivel de superficie.
- La casilla del filtro de mapa GANG RETALIATION ahora sí controla el círculo de la zona de búsqueda de recompensas: antes compartía variante de marcador con muchísimos otros mappins ajenos al mod, así que (des)tildarla no le hacía nada al círculo, y destildar todas las casillas igual podía dejar ocultos pins de otros mods.
- Historial e Historial de Banda ahora listan los eventos de más nuevo a más viejo, sin la línea final redundante "Now" (el panel de GANGS ya muestra el día actual arriba).
- Las redadas cerca de V ahora solo apuntan a una banda que de verdad tiene pie en tu distrito actual - una redada de Barghest en Dogtown ya no puede ir contra, por ejemplo, un Némesis de Maelstrom sin presencia ahí. El territorio de los Wraiths en las Badlands también se conecta a esto, para una lista verificada de vecindarios reales que ahora se ve en Territorio (agrupada como **Eastern Badlands**: Red Peaks, Rocky Ridge, Sierra Sonora, Vasquez Pass; y **Southern Badlands**: Biotechnica Flats, Jackson Plains, Laguna Bend, Las Palapas Motel, Poppy Farm) - el juego base nunca le dio a ningún distrito de las Badlands datos de afiliación de banda como sí hace con los distritos de la ciudad, así que esto se conecta directamente.
- Las emboscadas en vehículo ya no aparecen en un lugar sin camino real (una azotea, por ejemplo) cuando no hay tráfico cerca para anclar la aparición - en ese caso cae a una emboscada a pie, excepto en las Badlands, que son lo bastante abiertas como para igual colocar ahí una emboscada en vehículo.
- Los Shards de Intel recogidos de un pandillero caído podían quedar atascados en el inventario en vez de desaparecer al recogerlos como deberían; un chequeo periódico ahora retira los que se cuelan.
- Un NPC huyendo (Némesis o no) podía terminar su reacción inicial de "huir" y quedarse parado en el lugar en vez de seguir huyendo; esa reacción ahora se refuerza periódicamente para que siga corriendo hasta que de verdad te pierda de vista o lo atrapes.
- Un Némesis noqueado o matado justo cuando termina una redada de la NCPD/Barghest igual podía recibir el rumor de "se disparó para escapar" en vez de registrarse como tu muerte - el chequeo de fin de redada ahora tiene en cuenta una muerte que todavía está esperando su ventana de confirmación por decapitación.

#### Cambiado
- Los contratos se cobran con cualquier derribo hecho por ti (noqueo o muerte). Se quitó la condición de "que no vuelva". Los contratos de Jefe siguen exigiendo que el Jefe caiga dentro de su guarida.

#### Añadido
- **Bounty Board.** Botón nuevo debajo de JOURNAL. Los fixers ponen precio a los Némesis que te conocen; elimínalos cumpliendo el contrato para cobrar, con bonos por aprovechar sus debilidades.
- Los fixers mandan las novedades del Bounty Board por SMS (nuevo ajuste **Avisos del Bounty Board por SMS**, activado por defecto; apagado muestra un aviso corto en pantalla).
- Los SMS del Bounty Board ahora quedan en el teléfono: llegan a un hilo **Bounty Board** dentro del contacto del fixer real (Padre, Regina Jones, Wakako Okada, Dakota Smith, Mr. Hands, Rogue, El Capitán). Los fixers que todavía no conoces escriben desde un contacto **Bounty Board**. Los detalles de cada contrato están en el Bounty Board.
- **Zona de búsqueda.** Acepta un contrato y el fixer te marca una zona de búsqueda de unos 70-80 m alrededor de donde vieron al objetivo: un círculo en el minimapa y el encargo del diario con su ruta de GPS en el mapa. Entra al círculo y el objetivo aparece con 2 o 3 escoltas; si te alejas (más de 250 m, fuera de combate) se van, y vuelven cuando regresas. La zona desaparece al cobrar, fallar o vencer el contrato. Los contratos aceptados antes de esta versión también reciben su zona.
- **Contratos de Jefe.** Contratos raros (cerca de un 12 % al día, uno a la vez) sobre el Jefe de una banda, que tiene que morir **dentro de su guarida**: si cae en otro sitio, el contrato sigue abierto. La zona es un círculo amplio (400 m, 250 m cuando tienes 50 % de intel de esa banda) en algún punto alrededor de la guarida sin revelarla, y sigue a la guarida si la banda se muda. Si ya localizaste la guarida no hay círculo: está en tu mapa. Los Jefes ya no salen en los contratos normales.
- Los contratos del Bounty Board llegan como **ofertas**: abre el contrato y pulsa **ACEPTAR CONTRATO** (o F) para tomarlo. Hasta 3 contratos aceptados y 3 ofertas pendientes a la vez. Solo cobran los contratos aceptados: si eliminas al objetivo de una oferta que no aceptaste, pierdes el contrato. Las ofertas vencen igual que los contratos.
- Los contratos también dan **XP** (Soldado 350, Teniente 650, Jefe 1.000, +50 por escape, hasta +250) y algo de **Street Cred**.
- Los Intel Shards también revelan un rasgo oculto de uno de los Némesis de la banda, empezando por el de mayor rango.
- El escáner muestra los rasgos del Némesis en su propia sección RASGOS.
- Todo Némesis que cae, noqueado o muerto, ahora lleva un Shard de intel.
- Una rara sorpresa de Rogue: de vez en cuando uno de sus contratos viene marcado como **ESPECIAL**. Completa todos los opcionales y ella tiene algo para ti.
- **Historial fusionado a la pantalla GANGS.** La pantalla del add-on independiente Gang Retaliation History se reemplaza por dos pestañas nuevas en el panel de detalle de GANGS: **Historial** (los eventos propios del Némesis seleccionado) y **Historial de Banda** (todo evento marcado con toda su banda). Si tenías el add-on viejo instalado, su registro se migra a este mod automáticamente la primera vez que cargues con esta versión - no hay que hacer nada a mano. Un botón de depuración **Reset History Import** (ventana de CET, junto a Clear Log) reintenta esa migración cuando haga falta, para quien tenga algún problema.
- Historial e Información ahora muestran una insignia de recompensa en un Némesis con contrato abierto; al hacerle clic se salta directo a ese contrato en el Bounty Board.
- GANGS y Bounty Board tienen cada uno un botón junto a su propio título para saltar directo al otro.
- Botón de debug **Clear Log** (ventana de CET, junto a "Clear campaign"): borra permanentemente el historial de la campaña activa. No toca el historial guardado de otras campañas.
- El título de la ventana de CET ahora muestra la versión instalada.

## [1.4.10] - 2026-11-19

### English

#### Changed
- **Nemesis detail card now scrolls.** A nemesis with a lot of traits no longer spills past the card's bottom edge - the card scrolls (mouse wheel, gamepad, or a draggable bar) below the name and title.
- **Fallen roster improvements.** Fallen cards are now tall enough to show the cause of death without it running past the card. Click any fallen nemesis to see their full info in the side panel, same as a living one. The "+N" count is now a button that expands the full fallen list with a horizontal scrollbar.

### Español

#### Cambiado
- **La ficha de un Némesis ahora tiene scroll.** Un Némesis con muchos rasgos ya no se sale por debajo de la ficha - ahora se puede desplazar (rueda del mouse, mando o una barra arrastrable) debajo del nombre y el título.
- **Mejoras en los caídos.** Las fichas de caídos ahora son más altas para que la causa de muerte no se salga de la ficha. Hacé clic en cualquier caído para ver su información completa en el panel lateral, igual que uno vivo. El contador "+N" ahora es un botón que despliega la lista completa de caídos con una barra de desplazamiento horizontal.

Thanks to **RedFalcon** for all of this work. / Gracias a **RedFalcon** por todo este trabajo.

## [1.4.9] - 2026-11-18

### English

#### Changed
- **Intel Shards.** Knock out a gang member and his body carries a gang-branded **Intel Shard**. Loot it and the "Extracting intel" bar fills up and gives you the same intel as before (common +5%, Soldier +10%, Lieutenant +25%, Boss +50%). Kill him before you loot it and the shard is destroyed. This replaces the old "press 1" extraction and its map marker.
- **Takedowns count.** Grabs and finishers now go through gang detection like any other hit: a non-lethal takedown can give a shard or create a Nemesis.
- **Knocked out can mean Nemesis.** A gang member you leave unconscious can become a Nemesis (new setting **Knockout promotion chance**, 40% by default). He shows up 1 to 2 days later. Gangers who never spotted V (stealth takedowns, barrel kills, blind quickhacks) don't count.
- **Finishing a Nemesis off.** Decapitation is always permanent, even if it lands a moment after the kill. Losing another limb is not: that Nemesis comes back with chrome.
- **Map filter renamed.** The STRONGHOLDS checkbox is now **GANG RETALIATION**.
- **More names.** Every gang has around 40 to 50 names and handles instead of 12 to 16 (from the Expanded Names lists).
- **Nemesis marker by rank.** The marker over a Nemesis's head is white, red or gold for Soldier, Lieutenant or Boss.
- New messages for Nemeses who come back after being knocked out or dismembered.
- The installed version shows as the last row in Mod Settings.

### Español

#### Cambiado
- **Shards de intel.** Deja inconsciente a un pandillero y su cuerpo lleva un **Shard de intel** de su banda. Recógelo y la barra "Extrayendo información" se llena y te da la misma intel que antes (común +5 %, Soldado +10 %, Teniente +25 %, Jefe +50 %). Si lo matas antes de recogerlo, el shard se destruye. Reemplaza a la extracción con "1" y a su marcador en el mapa.
- **Los derribos cuentan.** Los agarres y remates pasan por la detección de bandas como cualquier golpe: un derribo no letal puede dar un shard o crear un Némesis.
- **Un noqueado puede volverse Némesis.** Un pandillero que dejas inconsciente puede volverse Némesis (nuevo ajuste **Probabilidad de ascenso por derribo**, 40 % por defecto). Aparece 1 o 2 días después. No cuentan los que nunca vieron a V (derribos sigilosos, barriles, hackeos a ciegas).
- **Rematar a un Némesis.** La decapitación siempre es definitiva, aunque llegue un instante después de la muerte. Perder otro miembro no: ese Némesis vuelve con implantes.
- **Filtro del mapa renombrado.** La casilla GUARIDAS ahora es **GANG RETALIATION**.
- **Más nombres.** Cada banda tiene entre 40 y 50 nombres y apodos en vez de 12 a 16 (de las listas de Expanded Names).
- **Marcador de Némesis por rango.** El marcador sobre la cabeza de un Némesis es blanco, rojo o dorado según sea Soldado, Teniente o Jefe.
- Mensajes nuevos para los Némesis que vuelven después de quedar noqueados o desmembrados.
- La versión instalada aparece como última fila en Mod Settings.

Thanks to **RedFalcon** for all of this work. / Gracias a **RedFalcon** por todo este trabajo.

## [1.4.8] - 2026-11-17

### English

#### Changed
- **Map filter renamed.** The STRONGHOLDS checkbox is now **GANG RETALIATION** and controls both strongholds and intel markers.

#### Fixed
- **Intel markers.** Knocked-out gang members you can extract data from no longer use the game's "cyberpsycho" skull marker; they share the hidden marker variant strongholds use, with the `codex_glossary` icon. Hovering one shows "{gang} intel target" and a short description. The marker is now restored after loading a save (the extract prompt already survived a reload; the map marker did not).

### Español

#### Cambiado
- **Filtro del mapa renombrado.** La casilla GUARIDAS ahora es **GANG RETALIATION** y controla tanto las guaridas como los objetivos de intel.

#### Arreglado
- **Objetivos de intel.** Los pandilleros inconscientes de los que se puede extraer datos ya no usan el marcador de calavera "ciberpsicópata" del juego; comparten la variante de marcador oculta de las guaridas, con el ícono `codex_glossary`. Al pasar el cursor se muestra "Objetivo de intel de {gang}" y una breve descripción. El marcador ahora se restaura al cargar una partida (el aviso de extracción ya sobrevivía a una recarga; el marcador del mapa no).

Thanks to **RedFalcon** for this work.

## [1.4.7] - 2026-11-17

### English

#### Fixed
- **Crash cycling map filters with Q/E.** The filter code called `GetScriptData()` on marker widgets the game had already freed.

#### Added
- **Stronghold map marker.** Strongholds use their own marker variant (`CPO_PingDoorVariant`), so the game filters them itself; the old hide/show/replay code was removed. Compatible with Map Icons Framework.
- **Stronghold map tooltip.** Title "Stronghold ({gang})", description, and a gang banner image at the bottom (new `GangRetaliationBanners.archive`).
- **Setting "Stronghold map banner"** (on by default) to show or hide the banner.

### Español

#### Arreglado
- **Crash al cambiar de filtro de mapa con Q/E.** El código del filtro llamaba a `GetScriptData()` sobre widgets de marcador que el juego ya había liberado.

#### Añadido
- **Marcador de guarida en el mapa.** Las guaridas usan su propia variante de marcador (`CPO_PingDoorVariant`), así que el juego las filtra por sí mismo; se eliminó el código anterior de ocultar/mostrar/repetir. Compatible con Map Icons Framework.
- **Tooltip de guarida en el mapa.** Título "Guarida ({gang})", descripción, e imagen del banner de la pandilla al final (nuevo `GangRetaliationBanners.archive`).
- **Ajuste "Banner de guaridas en el mapa"** (activado por defecto) para mostrar u ocultar el banner.

Thanks to **RedFalcon** for this work.

## [1.4.6] - 2026-11-16

### English

#### Fixed
- **Crash on the map.** The STRONGHOLDS filter could read a map marker the game had already removed.
- **STRONGHOLDS filter.** With STRONGHOLDS as the only checked box, the map shows only strongholds
  (before, they stayed hidden). With no box checked, the map shows everything, strongholds included.

Thanks to **RedFalcon** for finding the fix and writing the code for it.

### Español

#### Arreglado
- **Crash en el mapa.** El filtro GUARIDAS podía leer un marcador del mapa que el juego ya había
  borrado.
- **Filtro GUARIDAS.** Con GUARIDAS como única casilla marcada, el mapa muestra solo las guaridas
  (antes quedaban ocultas). Sin ninguna casilla marcada, el mapa muestra todo, guaridas incluidas.

Gracias a **RedFalcon** por encontrar el arreglo y escribir el código.

## [1.4.5] - 2026-11-16

### English

#### Added
- **Intel.** Knock a ganger out and press **1** ("Extract data"): an "Extracting intel" bar appears and
  fills in 3 seconds. Stay close or it is cancelled. Each extraction adds intel on that gang: common
  ganger +5%, Soldier +10%, Lieutenant +25%, Boss +50%. Common gangers can be extracted at most once
  per fight. A Nemesis brought below his flee line may, on a coin flip, fall unconscious instead of
  running away (only if he is not the last one standing). Knocked-out gangers you can extract from
  get a marker over the body, also on the minimap.
- **Intel bar.** NEMESIS → GANGS shows the intel you have on each gang, and "STRONGHOLD LOCATED" at 100%.
- **Gang Retaliation History integration.** With RedFalcon's add-on installed, the NEMESIS screen
  gets a HISTORY tab (click it, or TAB from ARSENAL). Add-ons can also open the NEMESIS screen on a
  given view (`GRMenuData.OpenView` / `RequestView`).

#### Changed
- **Strongholds move.** Each gang picks its stronghold among the places where the game already puts
  its gangers (organized crime activities first, then reported crimes), away from missions, safe
  spots, V and other strongholds. Take it and the gang moves somewhere else, and your intel on it
  drops back to 0. Voodoo Boys and Barghest keep their fixed stronghold.
- **Strongholds are hidden until you find them.** A gang's stronghold only shows on the map once you
  have 100% intel on that gang, or after you reach or take it. This also applies to existing saves.
- **New stronghold icon** on the map, minimap and world marker, with its own title
  ("Stronghold (gang)") instead of the NCPD one.
- **STRONGHOLDS map filter.** A new checkbox in the map's custom filter shows or hides strongholds,
  on by default. Strongholds no longer disappear when the NCPD scanner filter is off.
- **Nemeses are immune to traffic.** A car V is not driving (traffic, police, allies, a driverless
  car) no longer hurts or kills a Nemesis, including the fall right after the hit. Running one over
  with V's own car still counts.

#### Fixed
- **Stronghold guards no longer float or ignore V.** The stronghold now fills when V is about 70 m
  away instead of 120 m, each guard waits for solid ground and appears out of V's sight, and guards
  are awake and able to spot V from the start.
- **Invincible Nemeses.** A Nemesis who came from a mission ganger could keep that ganger's
  god mode (took no damage, or could not die). The mod now removes it when it spawns.
- **Enemies no longer end up inside buildings.** Fleeing Nemeses and leftover gangers walking away
  only move to a reachable spot on the street, on the same floor and out of V's sight. If there is
  none, they stay where they are.

### Español

#### Nuevo
- **Intel.** Deja inconsciente a un pandillero y pulsa **1** ("Extraer datos"): aparece la barra "Extrayendo información"
  y se llena en 3 segundos. Si te alejas, se cancela. Cada extracción suma intel de esa banda:
  pandillero común +5 %, Soldado +10 %, Teniente +25 %, Jefe +50 %. A los comunes se les puede
  extraer como mucho a uno por pelea. Un Némesis que baja de su línea de huida puede, a cara o cruz,
  caer inconsciente en vez de huir (solo si no es el último en pie). Los caídos a los que puedes
  extraer datos llevan un marcador sobre el cuerpo, también en el minimapa.
- **Barra de intel.** NÉMESIS → BANDAS muestra la intel que tienes de cada banda, y "GUARIDA
  LOCALIZADA" al 100 %.
- **Integración con Gang Retaliation History.** Con el add-on de RedFalcon instalado, la pantalla
  NÉMESIS tiene una pestaña HISTORIAL (clic, o TAB desde ARSENAL). Los add-ons también pueden abrir
  la pantalla NÉMESIS en una vista concreta (`GRMenuData.OpenView` / `RequestView`).

#### Cambiado
- **Las guaridas se mudan.** Cada banda elige su guarida entre los lugares donde el juego ya pone a
  sus pandilleros (primero actividades de crimen organizado, después crímenes denunciados), lejos de
  misiones, lugares seguros, V y otras guaridas. Si la tomas, la banda se muda a otro lado y tu intel
  sobre ella vuelve a 0. Voodoo Boys y Barghest mantienen su guarida fija.
- **Las guaridas están ocultas hasta que las encuentras.** La guarida de una banda solo sale en el
  mapa con su intel al 100 %, o después de llegar a ella o tomarla. También en partidas existentes.
- **Ícono nuevo de guarida** en el mapa, el minimapa y el marcador del mundo, con título propio
  ("Guarida (banda)") en vez del de la NCPD.
- **Filtro GUARIDAS en el mapa.** Una casilla nueva en el filtro personalizado del mapa muestra u
  oculta las guaridas, prendida por defecto. Las guaridas ya no desaparecen al apagar el filtro del
  escáner NCPD.
- **Los Némesis son inmunes al tráfico.** Un auto que no maneja V (tráfico, policía, aliados, un
  auto sin conductor) ya no hiere ni mata a un Némesis, tampoco con la caída justo después del golpe.
  Atropellarlo con el auto de V sigue contando.

#### Arreglado
- **Los guardias de las guaridas ya no flotan ni ignoran a V.** La guarida se llena cuando V está a
  unos 70 m en vez de 120 m, cada guardia espera a tener suelo firme y aparece fuera de la vista de
  V, y los guardias están despiertos y pueden detectar a V desde el principio.
- **Némesis invencibles.** Un Némesis que salió de un pandillero de misión podía heredar su modo
  dios (no recibía daño o no podía morir). Ahora el mod se lo quita al aparecer.
- **Los enemigos ya no quedan dentro de edificios.** Los Némesis que huyen y los pandilleros que se
  van al terminar un encuentro solo se mueven a un punto alcanzable en la calle, en el mismo piso y
  fuera de la vista de V. Si no hay ninguno, se quedan donde están.

## [1.4.0] - 2026-11-13

### English

#### Added
- **Gang strongholds (beta).** The locations may still change in future versions. Each gang now has a fixed stronghold in its own part of the city (the
  Barghest one is in Dogtown and needs Phantom Liberty). While the gang has at least one living
  Nemesis, its stronghold is on the map from the start: they all live there, the Boss in the middle,
  with guards around them (more for each living Lieutenant). Get close and they are at their posts.
  Kill them all and the stronghold falls and leaves the map. It comes back when the gang has
  Nemeses again.
- **Unique Boss weapons.** Every gang has its own signature weapon, and each Boss carries a copy with
  his name on it ("Joaquín's Overture"). It has an elemental bonus (electric, thermal or chemical,
  tied to the Boss's traits) that grows each time the Boss escapes you. Kill the Boss and the weapon
  is yours, scaled to V's level, and its elemental damage shows in the inventory tooltip. Scan a
  Boss to see his weapon in his detail panel.
- **ARSENAL view.** The NEMESIS screen has a third view (TAB): your Boss weapons, gang by gang, with
  their icon, element, bonus and the Boss you took them from.
- **Augment.** Fuse a copy into your gang weapon: the copy is destroyed, you choose which element
  stays, the bonus becomes the higher one x1.10 (max 60%) and the weapon gains a level (I to V,
  +5% damage each).

#### Changed
- **Barghest raids in Dogtown.** In Dogtown the NCPD does not raid: Barghest soldiers do. They hunt
  Nemeses of other gangs, with their own messages and no NCPD bounty SMS.
- **Bosses no longer ambush V.** They have better things to do. You still meet them in gigs,
  reinforcements, raids and their strongholds.

#### Fixed
- **Loading a save no longer starts a new campaign.** Sometimes the first load after launching the
  game created a new, empty campaign instead of continuing yours. Your saved campaign was never lost.
- **Drones and mechs no longer become Nemeses.** A drone, mech or robot that survived a fight could
  be promoted and later come back as a "Nemesis". Machines are now never promoted, and machine
  Nemeses saved by an older version are removed from the campaign when it loads.
- **No more ambushes underwater.** Ambushes no longer start while V is swimming or diving.
- **No more ambushes on top of a mission.** Ambushes no longer start within 150 m of the objective
  of the tracked job. Gang skirmishes follow the same rules (no swimming, no mission objective nearby).

### Español

#### Nuevo
- **Guaridas de bandas (beta).** Las ubicaciones todavía pueden cambiar en próximas versiones. Cada banda tiene ahora una guarida fija en su zona de la ciudad (la de
  Barghest está en Dogtown y necesita Phantom Liberty). Mientras la banda tenga al menos un Némesis
  vivo, su guarida aparece en el mapa desde el principio: todos viven ahí, el Jefe en el centro, con
  guardias alrededor (más por cada Teniente vivo). Al acercarte están en sus puestos. Si los matás a
  todos, la guarida cae y sale del mapa. Vuelve cuando la banda tiene Némesis otra vez.
- **Armas únicas de Jefe.** Cada banda tiene su arma propia y cada Jefe lleva una copia con su
  nombre ("Overture de Joaquín"). Tiene un bono elemental (eléctrico, térmico o químico, según los
  rasgos del Jefe) que sube cada vez que se te escapa. Si lo matás, el arma es tuya, al nivel de V.
  Su daño elemental aparece en el tooltip del inventario. Escaneá a un Jefe para ver su arma en su
  panel.
- **Vista ARSENAL.** La pantalla NÉMESIS tiene una tercera vista (TAB): tus armas de Jefe, banda por
  banda, con su ícono, elemento, bono y el Jefe al que se la sacaste.
- **Aumento.** Fusioná una copia con el arma de tu banda: la copia se destruye, elegís qué elemento
  queda, el bono pasa a ser el más alto x1,10 (tope 60 %) y el arma sube un nivel (de I a V, +5 % de
  daño cada uno).

#### Cambiado
- **Redadas de Barghest en Dogtown.** En Dogtown no hace redadas la NCPD sino soldados de Barghest.
  Cazan Némesis de otras bandas, con avisos propios y sin el SMS de recompensa de la NCPD.
- **Los Jefes ya no emboscan a V.** Tienen mejores cosas que hacer. Los seguís cruzando en gigs,
  refuerzos, redadas y en sus guaridas.

#### Arreglado
- **Cargar una partida ya no empieza una campaña nueva.** A veces la primera carga después de abrir
  el juego creaba una campaña nueva y vacía en vez de seguir la tuya. La campaña guardada nunca se
  perdía.
- **Los drones y los mechs ya no se vuelven Némesis.** Un drone, mech o robot que sobrevivía a una
  pelea podía ascender y volver después como "Némesis". Ahora las máquinas nunca ascienden, y los
  Némesis-máquina guardados por una versión anterior se borran de la campaña al cargarla.
- **No más emboscadas bajo el agua.** Las emboscadas ya no empiezan mientras V nada o bucea.
- **No más emboscadas encima de una misión.** Las emboscadas ya no empiezan a menos de 150 m del
  objetivo del trabajo que V está siguiendo. Las escaramuzas entre bandas siguen las mismas reglas
  (ni nadando ni cerca del objetivo de una misión).

## [1.3.4] - 2026-11-10

### English

#### Fixed
- **Fleeing gangers now really get away.** Before, a ganger from the world who fled turned back to
  fight after 30 m and V almost always killed them, so nobody escaped. Now they run in panic the way
  civilians do and keep running. Once V loses sight of them, or they are still alive when the fight
  ends, they become a Nemesis. If V catches up and shoots them, they fight again.
- **No more escapes in plain sight.** An ambush escort used to count as escaped after 25 s even if V
  was looking at them from 10 m away. Now they escape after 3 s out of V's sight and more than 25 m
  away, or after passing 50 m. If they can't break line of sight in 60 s, they turn and fight.
- **A fight that ended while someone was running no longer erases the escape.** If they came back
  to fight and survived, they used to be forgotten. Now they still count as fled.
- **They start running right away.** Before, the escape waited up to 1 s, and V could finish them
  off first.
- **Ambush escorts no longer get pulled back into the fight while fleeing.** The check that wakes up
  passive ambushers was treating a fleeing escort as passive and sending them back at V.
- **"Last one standing" really means last.** Before, only gangers that had shot or been shot counted,
  so one could flee while friends were still arriving. Now the enemies V is tracking count too.
- **Nobody vanishes in front of V anymore.** When an ambush, NCPD raid or gang skirmish ended,
  everyone it had spawned (survivors, bodies and the ambush car) was deleted at once, even in plain
  sight, and a fleeing escort could blink out mid-run. Now survivors stop fighting and walk away,
  and each one is removed only when V isn't looking: survivors out of sight past 30 m (or 80 m
  anywhere), bodies out of sight, and the car out of sight and never while V is driving it.
  A Nemesis killed while walking away still counts as killed.
- **Panic escape.** When the last one standing flees, the game's own panic reaction takes over, with
  a higher priority than combat, so they bolt in plain sight instead of turning around to fight
  again or blinking across the street in front of V. A Nemesis's icon and boss bar disappear right
  away. They count as fled and come back as a Nemesis.
- **A far-off or idle enemy no longer blocks the escape.** The "last one standing" check counted any
  hostile V had tracked, even one far away or not fighting, so nobody fled. Now only enemies in
  combat within 40 m count.
- **Indirect kills now count for V.** If V blew up a car with a Nemesis inside (shooting it until it
  explodes or with the self-destruct quickhack) or took them down from a grab (lethal or not), the
  mod said "nobody knows who did it" and the gang lost no strength. Those kills left no hit from V
  to read, so the mod now also checks who the game itself blames for the death.
- **A Nemesis who just escaped no longer ambushes right away.** They wait at least 1 game day after
  escaping V before their next ambush, so they have time to grow. Other Nemeses can still ambush
  in the meantime. Saves from older versions are not affected until the next escape.

### Español

#### Arreglado
- **Los pandilleros que huyen ahora escapan de verdad.** Antes, un pandillero del mundo que huía
  volvía a pelear a los 30 m y V casi siempre lo mataba, así que nadie escapaba. Ahora corre en
  pánico como los civiles y sigue corriendo. Cuando V lo pierde de vista, o si sigue vivo al terminar
  el combate, pasa a ser Némesis. Si V lo alcanza y le dispara, vuelve a pelear.
- **Ya no escapan a la vista.** Un escolta de emboscada contaba como escapado a los 25 s aunque V lo
  estuviera mirando a 10 m. Ahora escapa tras 3 s fuera de la vista de V y a más de 25 m, o al pasar
  50 m. Si en 60 s no logra perderse de vista, se da vuelta y pelea.
- **Si el combate terminaba mientras alguien corría, se perdía su huida.** Si después volvía a
  pelear y sobrevivía, se olvidaba. Ahora sigue contando como huido.
- **Empiezan a correr enseguida.** Antes la huida esperaba hasta 1 s y V podía rematarlo antes.
- **Las escoltas de emboscada ya no vuelven a la pelea mientras huyen.** El control que despierta a
  los emboscados pasivos tomaba como pasivo al que huía y lo mandaba de nuevo contra V.
- **"El último en pie" es de verdad el último.** Antes solo contaban los que habían disparado o
  recibido un tiro, así que uno podía huir con compañeros todavía llegando. Ahora también cuentan
  los enemigos que V tiene detectados.
- **Ya nadie desaparece delante de V.** Al terminar una emboscada, una redada de la NCPD o una
  escaramuza entre bandas, se borraba de golpe todo lo que había generado (sobrevivientes, cadáveres
  y el auto de la emboscada), aunque V lo estuviera mirando, y un escolta que huía podía esfumarse
  en plena carrera. Ahora los sobrevivientes dejan de pelear y se van caminando, y cada uno se borra
  solo cuando V no lo mira: los vivos fuera de la vista a más de 30 m (o a más de 80 m), los
  cadáveres fuera de la vista, y el auto fuera de la vista y nunca con V manejándolo. Un Némesis
  que muere mientras se va sigue contando como muerto.
- **Huida en pánico.** Cuando el último en pie huye, toma el control la reacción de pánico del propio
  juego, con más prioridad que el combate. Así sale corriendo a la vista en vez de darse vuelta a
  pelear de nuevo o teletransportarse al otro lado de la calle delante de V. El ícono y la barra de
  jefe de un Némesis se van enseguida. Cuenta como huido y vuelve como Némesis.
- **Un enemigo lejano o quieto ya no frena la huida.** El control de "último en pie" contaba a
  cualquier hostil que V tuviera detectado, aunque estuviera lejos o sin pelear, y nadie huía. Ahora
  solo cuentan los enemigos en combate a menos de 40 m.
- **Las muertes indirectas ahora cuentan para V.** Si V volaba un auto con un Némesis adentro (a
  tiros hasta que explota o con el hackeo de autodestrucción) o lo derribaba después de agarrarlo
  (letal o no), el mod decía "nadie sabe quién fue" y la banda no perdía fuerza. Esas muertes no
  dejaban ningún golpe de V para leer, así que ahora el mod también mira a quién culpa el propio
  juego por la muerte.
- **Un Némesis que acaba de escapar ya no embosca enseguida.** Espera al menos 1 día de juego
  después de escapar de V antes de su próxima emboscada, así tiene tiempo de crecer. Mientras
  tanto pueden emboscar otros Némesis. Las partidas de versiones anteriores no cambian hasta el
  próximo escape.

## [1.3.3] - 2026-11-03

### English

#### Added
- **They Will Remember integration (optional).** When a TWR vengeance squad of a gang with a living
  Nemesis fights V, that Nemesis may join and lead it (same chance as gig reinforcements). TWR's
  grudge (gang hostile, recent kills) raises the ambush chance, up to x2.
  - **Vengeance warning:** when TWR picks a gang to strike back, that gang's Boss or Lieutenant
    Nemesis who knows V texts V first (new messages in the "Unknown number" thread).
  - **Money doesn't buy a Nemesis:** if V pays TWR's redemption to a gang, TWR forgets, but its
    Boss or Lieutenant Nemesis turns it down by text. Their ambushes drop to half for 3 game days.
- **Drug Dealer integration (optional).** Gang Retaliation's ambushes, raids and skirmishes wait while a
  Drug Dealer job has enemies alive. A Nemesis may show up with the gang raiding your business or
  defending its turf. Your dealer rank raises the ambush chance (up to x1.48). Your Drug Dealer
  soldiers never become Nemeses, and an enemy that Drug Dealer removes while fleeing no longer counts
  as escaped.
  - **Turf:** in a zone V contests in Drug Dealer, its gangs ambush more (x1.25); in a zone V
    controls, they want it back (x1.5). The NEMESIS menu shows it: "TAKEN BY V" / "CONTESTED BY V"
    on each neighborhood, a line in the district detail, and "Territory lost to V: ..." on each gang.
  - **Terror:** Drug Dealer's terror makes gangers flee sooner (up to +15% on the flee health; the
    flee mark on the health bar moves with it).
- Both work only if the other mod is installed; without it nothing changes.

#### Changed
- **Tougher Nemeses.** They had the same health as a regular ganger. Now health scales with rank:
  Soldier x1.5, Lieutenant x2.5, Boss x4 (escorts unchanged). New Mod Settings category "Nemesis
  toughness" to tune each rank, plus an optional "Level based on V" (off by default: district level,
  as before) with extra levels per rank.
- **Quieter Nemesis notifications.** Updates (escapes, rumors, promotions, deaths...) now go to
  the side log, like looted items, with no sound and no screen buzz. The old big warning in the
  middle of the screen is still available: Mod Settings > General > "Center-screen notifications".
- **No notifications during cutscenes.** They wait until quest scenes (e.g. Johnny's memories),
  braindances and menus are over, then show one by one.

#### Fixed
- **Jackie removed from old saves.** 1.3.2 stopped Jackie from becoming a Nemesis, but a Jackie
  Nemesis created before that stayed in the save. It is now removed when the game loads.

### Español

#### Nuevo
- **Integración con They Will Remember (opcional).** Cuando un escuadrón de venganza de TWR de una
  banda con un Némesis vivo pelea con V, ese Némesis puede unirse y encabezarlo (misma probabilidad
  que los refuerzos en gigs). El rencor de TWR (banda hostil, muertes recientes) sube la probabilidad
  de emboscada, hasta x2.
  - **Aviso de venganza:** cuando TWR elige una banda para vengarse, su Jefe o Teniente Némesis que
    conoce a V le escribe antes (mensajes nuevos en el hilo "Número desconocido").
  - **El dinero no compra a un Némesis:** si V paga a una banda el perdón de TWR, TWR olvida, pero su
    Jefe o Teniente Némesis lo rechaza por mensaje. Sus emboscadas bajan a la mitad durante 3 días de
    juego.
- **Integración con Drug Dealer (opcional).** Las emboscadas, redadas y escaramuzas de Gang
  Retaliation esperan mientras un trabajo de Drug Dealer tenga enemigos vivos. Un Némesis puede
  aparecer con la banda que asalta tu negocio o defiende su territorio. Tu rango de dealer sube la
  probabilidad de emboscada (hasta x1.48). Tus soldados de Drug Dealer nunca se vuelven Némesis, y un
  enemigo que Drug Dealer borra mientras huye ya no cuenta como escapado.
  - **Territorio:** en una zona que V disputa en Drug Dealer, sus bandas emboscan más (x1.25); en una
    zona que V controla, la quieren recuperar (x1.5). El menú NÉMESIS lo muestra: "EN MANOS DE V" /
    "DISPUTADO CON V" en cada barrio, una línea en el detalle del distrito y "Territorio perdido ante
    V: ..." en cada banda.
  - **Terror:** el terror de Drug Dealer hace que los pandilleros huyan antes (hasta +15% en la vida
    para huir; la marca de huida en la barra de vida se mueve con él).
- Las dos funcionan solo si el otro mod está instalado; sin él no cambia nada.

#### Cambiado
- **Némesis más duros.** Tenían la misma vida que un pandillero normal. Ahora la vida depende del
  rango: Soldado x1.5, Teniente x2.5, Jefe x4 (la escolta no cambia). Nueva categoría en Mod Settings,
  "Dureza de los Némesis", para ajustar cada rango, y una opción "Nivel según V" (apagada por defecto:
  nivel del distrito, como antes) con niveles extra por rango.
- **Avisos de Némesis más discretos.** Las novedades (escapes, rumores, ascensos, muertes...) ahora
  van al registro lateral, como los objetos saqueados, sin sonido ni vibración de pantalla. El aviso
  grande en el centro sigue disponible: Mod Settings > General > "Avisos en el centro de la pantalla".
- **Sin avisos durante las escenas.** Esperan a que terminen las escenas de misión (p. ej. los
  recuerdos de Johnny), las danzas cerebrales y los menús, y después salen de a uno.

#### Arreglado
- **Jackie se borra de partidas viejas.** La 1.3.2 impidió que Jackie se volviera Némesis, pero un
  Jackie Némesis creado antes seguía en la partida. Ahora se borra al cargar el juego.

## [1.3.2] - 2026-11-02

### English

#### Fixed
- **Jackie (and other allies) could become a Nemesis.** Jackie is a Valentino, so hitting him by
  accident in a fight made him a candidate. Companions and NPCs friendly to V are now ignored.

#### Changed
- **Vehicle ambushes start on the street.** The car now spawns next to a car that is already in
  traffic or parked nearby, facing the same way as the lane and pointing towards V, with a walking
  path to V. Before, it used any walkable point, which could be a sidewalk or a plaza, so some
  ambushes ended up on foot. If there is no usable car nearby, it falls back to the old method.
  Idea taken from They Will Remember.
- **Ambush cars drive faster** (they used to arrive after V had already left).
- **NCPD raids no longer pop up in front of V.** They now spawn behind or to the sides, outside a
  70° cone in front of V and with no line of sight. Every cop and ganger is checked, not just the
  center of each group (some used to appear in sight, inside walls or on another floor).
- **NCPD and gangers just staring at each other in raids.** Hostility between the two sides was
  set only once, when each NPC spawned; if its AI was not ready yet, it stayed passive. Now, every
  3 seconds, anyone not fighting is pointed at the nearest living enemy (like the passive Nemesis
  fix for ambushes).

### Español

#### Arreglado
- **Jackie (y otros aliados) podían volverse Némesis.** Jackie es Valentino, así que pegarle sin
  querer en una pelea lo volvía candidato. Ahora se ignoran los acompañantes y los NPC amistosos
  con V.

#### Cambiado
- **Las emboscadas en vehículo arrancan en la calle.** El auto ahora aparece junto a un auto que ya
  está en el tráfico o estacionado cerca, mirando como el carril y hacia V, con camino a pie hasta V.
  Antes usaba cualquier punto caminable, que podía ser una vereda o una plaza, y algunas emboscadas
  terminaban a pie. Si no hay un auto útil cerca, usa el método anterior. Idea tomada de They Will
  Remember.
- **Los autos de emboscada manejan más rápido** (antes llegaban cuando V ya se había ido).
- **Las redadas de la NCPD ya no aparecen delante de V.** Ahora aparecen detrás o a los costados,
  fuera de un cono de 70° delante de V y sin línea de vista. Se revisa a cada policía y pandillero,
  no solo el centro de cada grupo (algunos aparecían a la vista, dentro de paredes o en otro piso).
- **Policías y pandilleros que se quedaban mirándose en las redadas.** La hostilidad entre los dos
  bandos se ponía una sola vez, al aparecer cada NPC; si su IA no estaba lista, quedaba pasivo.
  Ahora, cada 3 segundos, a quien no esté peleando se le marca el enemigo vivo más cercano (como el
  arreglo de Némesis pasivos en las emboscadas).

## [1.3.1] - 2026-11-01

### English

#### Fixed
- **"I'm back" SMS missing from the phone.** When a Nemesis returned from the ripperdoc, the
  message only showed as a popup and never reached the inbox. It now goes to the "Unknown number"
  thread like the ambush threats.
- **Crashes in big fights and when combat ends.** The game delivers hits, deaths and combat changes
  on several threads at once. The mod updated its fight lists right there, so two threads could change them together and crash the game (reported with Wraiths in the Badlands). Now those events only queue a call, and the mod handles them on the main
  thread. Fighters are also kept by ID instead of by reference.

### Español

#### Arreglado
- **SMS de "volví" que no estaba en el teléfono.** Cuando un Némesis volvía del matasanos, el
  mensaje solo salía como aviso y nunca llegaba a la bandeja. Ahora va al hilo "Número
  desconocido", como las amenazas de emboscada.
- **Crashes en peleas grandes y al terminar el combate.** El juego entrega los golpes, las muertes y
  los cambios de combate en varios hilos a la vez (un escopetazo a un grupo, por ejemplo). El mod
  actualizaba sus listas de la pelea ahí mismo, así que dos hilos podían tocarlas juntos y el juego
  crasheaba (reportado con Wraiths en las Badlands). Ahora esos eventos solo agendan una llamada y
  el mod los procesa en el hilo principal. Los peleadores además se guardan por ID y no por
  referencia.

## [1.3.0] - 2026-10-31

### English

#### New
- **Bigger enemy health bar.** The bar over the enemy you look at can be scaled up (x1.5 by default,
  x1 to x2 in Mod Settings).
- **Flee line.** A yellow line on the enemy's health bar marks the health at which they'll run away
  if left last standing. It only shows when that ganger really can flee: not in scenes, vehicles or
  on bosses, so it never promises an escape that won't happen.
- **THREATS panel.** In combat, a box on the left lists the enemies targeting you. Each row shows
  the gang color, the name (the Nemesis name if it is one, otherwise the gang), the distance and a
  small health bar with its own flee line. Below the threshold, the bar turns amber.
  - The enemy you're looking at comes first, then Nemeses, then by distance. The rest show as
    "+N more".
  - It hides 3 s after combat and while the weapon wheel is open.
  - Same size at any resolution.
- **HUD options in Mod Settings** (new HUD category): enemy bar size, flee line on/off, threats
  panel on/off, panel X/Y position, size, background opacity and number of rows. Everything applies
  live, no restart needed.

#### Changed
- **Tracking a job no longer disables fleeing.** Before, with a main or side job tracked, nobody
  fled anywhere on the map, and almost everyone always tracks a job. Now fleeing is only blocked
  when V is within 150 m of that job's objective.
- **Gangers who flee and survive become Nemeses.** A ganger who fled and turned back to fight (so
  they don't leave the area) now becomes a Nemesis if still alive when combat ends, even with more
  health than the "wounded escape" threshold.
- **SMS-announced ambushes wait longer.** If they can't start (V in combat, indoors, in a vehicle),
  they retry for 30 minutes instead of 10 before being cancelled.

#### Fixed
- **Ambushes blocked by They Will Remember corpses.** The TWR squad check also counted dead members,
  which TWR doesn't remove while you're nearby. Now only living ones count.
- **Boss health bar stuck on screen.** When the Nemesis died, the ambush ended or you moved away
  (even by fast travel), the boss bar could stay at the top of the screen. It's now checked every
  second and removed if the Nemesis no longer exists, is dead or downed, or is more than 100 m away.
- **Nemeses spawning passive.** If the NPC wasn't ready when it spawned, it never entered combat
  and just stood there. Now, during the ambush, those still out of combat near V are provoked again
  every 3 s (up to 6 times).

### Español

#### Nuevo
- **Barra de vida del enemigo más grande.** La barra sobre el enemigo que mirás se puede agrandar
  (x1.5 por defecto, de x1 a x2 en Mod Settings).
- **Línea de huida.** Una línea amarilla en la barra del enemigo marca con cuánta vida va a huir si
  queda último en pie. Solo aparece cuando ese pandillero de verdad puede huir: no en escenas, en
  vehículos ni con jefes, así que nunca promete una huida que no va a pasar.
- **Panel AMENAZAS.** En combate, un recuadro a la izquierda lista a los enemigos que te tienen como
  objetivo. Cada fila lleva el color de la banda, el nombre (el del Némesis si lo es, si no el de la
  banda), la distancia y una barra de vida pequeña con su propia línea de huida. Por debajo del
  umbral, la barra se pone ámbar.
  - Primero el enemigo que mirás, después los Némesis y después por distancia. Los que no entran
    aparecen como "+N más".
  - Se oculta 3 s después del combate y mientras está abierta la rueda de armas.
  - Se ve del mismo tamaño en cualquier resolución.
- **Opciones de HUD en Mod Settings** (nueva categoría HUD): tamaño de la barra enemiga, línea de
  huida sí/no, panel de amenazas sí/no, posición X/Y del panel, tamaño, opacidad del fondo y
  cantidad de filas. Todo se aplica en vivo, sin reiniciar.

#### Cambiado
- **Seguir una misión ya no apaga las huidas.** Antes, con una misión principal o secundaria
  seguida, nadie huía en ningún lugar del mapa, y casi todos siguen siempre alguna misión. Ahora
  solo se bloquea la huida si V está a menos de 150 m del objetivo de esa misión.
- **Los que huyen y sobreviven se vuelven Némesis.** Un pandillero que huyó y vuelve a pelear para
  no salir de la zona ahora se convierte en Némesis si sigue vivo al terminar el combate, aunque
  tenga más vida que el umbral de "huida herida".
- **La emboscada anunciada por SMS espera más.** Si no puede salir (V en combate, bajo techo, en
  vehículo), reintenta durante 30 minutos en vez de 10 antes de cancelarse.

#### Arreglado
- **Emboscadas bloqueadas por cadáveres de They Will Remember.** El bloqueo por escuadrón de TWR
  contaba también a los miembros muertos, que TWR no borra mientras estés cerca. Ahora solo cuentan
  los vivos.
- **Barra de jefe trabada en pantalla.** Cuando el Némesis moría, la emboscada terminaba o te
  alejabas (incluso teletransportándote), la barra de jefe podía quedarse arriba de la pantalla.
  Ahora se revisa cada segundo y se quita si el Némesis ya no existe, está muerto o derribado, o
  quedó a más de 100 m.
- **Némesis que aparecían pasivos.** Si el NPC todavía no estaba listo cuando aparecía, no entraba
  en combate y se quedaba quieto. Ahora, mientras dura la emboscada, los que siguen fuera de combate
  cerca de V se vuelven a provocar cada 3 s (hasta 6 veces).

## [1.2.2] - 2026-10-29

### Arreglado
- **Crash al terminar un combate** (`GRDetection.OnPlayerCombatEnded`, reportado con They Will
  Remember, Dark Future y EDO). El texto de depuración se armaba siempre, aunque el log de
  depuración estuviera apagado, y la lista de candidatos se recorría mientras otro evento podía
  modificarla.
- **Némesis falsos con mods que borran NPCs.** Un pandillero que desaparece al acabar el combate
  (por ejemplo, un escuadrón de They Will Remember que el mod borra) ya no se asciende como
  "escapó herido".
- **"No se pudo escribir data/gang_retaliation.json".** Vortex no instalaba la carpeta `data`
  vacía y el mod no podía guardar a sus Némesis. Ahora viene con un archivo `.keep` adentro.

### Cambiado
- **Rendimiento.** La capa CET ya no consulta al juego en cada frame: todo va en un tick de 1 s.
  El menú NÉMESIS se reconstruye solo cuando cambian los datos, y no cada 2 s aunque esté
  cerrado. Medido con 44 Némesis: los picos bajan de 11 ms a 4 ms y casi no hay gasto en reposo.
- **Compatibilidad con They Will Remember.** Mientras haya un escuadrón de venganza de TWR en el
  mapa, no salen emboscadas, redadas de la NCPD ni escaramuzas de Gang Retaliation, para no
  sumar dos ataques a la vez. Sin TWR instalado no cambia nada.

## [1.2.1] - 2026-10-29

### Nuevo
- **Emboscadas en vehículo.** El Némesis y su escolta pueden llegar en coche, aparcar y bajarse.
  Si no hay sitio detrás de V, llegan a pie.
- **Casas de V.** Cerca de una casa de V no hay emboscadas (probabilidad 0 a menos de 60 m,
  normal a más de 300 m). El departamento H10 viene de fábrica; el resto se aprende al dormir
  2 noches en él.

### Arreglado
- **Emboscadas dentro del departamento o en pasillos.** Ahora solo aparecen a cielo abierto: si V
  está bajo techo, la emboscada anunciada espera a que salga. Tampoco salen en escenas donde V no
  puede sacar el arma.
- **Misiones que no se podían terminar porque el último enemigo huía.** No hay huidas en las
  misiones de historia que V tiene seguidas, y los NPCs del mundo ya no salen de la zona al huir.
- **Emboscadas atascadas.** Se cierran solas a los 40 s.
- Durante una emboscada, defenderse no cuenta como delito.

## [1.2] - 2026-10-28

### Nuevo
- **Redadas de la NCPD cerca de V.** Un Némesis de la zona y su escolta se enfrentan a una patrulla
  de 3 a 5 policías (más cuanto más alto el rango), a unos 30 m de V.
  - Probabilidad por minuto configurable en Mod Settings ("Redadas de la NCPD cerca de V", 10%),
    como mucho una cada 15 minutos.
  - V puede mirar, ayudar a la policía o ayudar a la banda. La banda nace hostil con V (así
    dispararle no es delito) y la policía, amistosa.
  - Durante la redada nadie huye: el Némesis pelea hasta el final.
  - Si el Némesis sobrevive, gana 2 de renombre y corre el rumor de que escapó.
- **Recompensa de la NCPD.** Si la banda cae entera con ayuda de V, la NCPD paga según el rango
  del Némesis: 1.000 / 2.500 / 5.000 eurodólares. Si V le pegó a algún policía, se descuenta la
  mitad "por gastos médicos de los agentes".
- **Contacto "NCPD" en el teléfono**, con su hilo "NCPD - Recompensas": 6 mensajes de pago
  normal y 3 de pago con descuento, en ES (con variantes para V mujer y V hombre) y EN.
- **Inmunidad ante la policía durante las redadas.** Desde que empieza hasta que termina y V
  enfunda el arma (como mucho 60 s después): nada de lo que haga V cuenta como delito, sin
  estrellas de búsqueda aunque una bala perdida le dé a un policía. Los policías de la redada se
  mantienen amistosos con V.
- **Tiroteos simulados con la NCPD** (fuera de cámara). Cada día, cada banda tiene una
  probabilidad (Mod Settings, "Tiroteos con la NCPD", 10%) de que la policía choque con uno de
  sus Némesis. Resultado: escapa (+2 renombre), muere (puede volver, como cualquier muerte
  normal) o lo arrestan 2-5 días. Mientras está arrestado no embosca ni sale en encargos. Todo
  llega como rumores.
- **Causa de muerte de cada Némesis.** Se registra quién le dio el último golpe: V (incluidos
  sus aliados, torretas y drones), la NCPD, otra banda u otra causa (caída, accidente). Se ve en
  el aviso y en el menú NÉMESIS (sección Caídos: "A manos de la NCPD", "A manos de Maelstrom"…).
- **Barra de vida de jefe** del juego para los Némesis vivos (no para su escolta), con su nombre
  completo. Se desactiva con el ajuste `bossBar`.

### Cambiado
- Solo las muertes a manos de V debilitan a la banda en la guerra de bandas. Un remate (disparo
  a la cabeza, explosión, desmembramiento) solo deja muerto para siempre al Némesis si lo dio V.
  Arreglo de compatibilidad con mods que añaden tiroteos entre bandas y policía (NCA).
- **Versión dev y versión release.** La carpeta de trabajo mantiene la ventana de CET
  "Gang Retaliation (dev)" con todos los botones de debug. El zip de `release.py` sale con una
  ventana mínima (campaña, Némesis vivos y muertos, día de juego).
- Nuevos botones de debug: "Debug: force NCPD clash" y "Debug: NCPD raid now".

### Corregido
- **Crash intermitente al huir el último en pie.** La huida se ejecutaba dentro del golpe de V o
  de la muerte de un compañero, a veces sobre un NPC que se estaba muriendo. Ahora se anota y se
  ejecuta en el siguiente tick, después de volver a comprobar que el NPC siga vivo. Además, si V
  y el NPC están pegados, la dirección de huida ya no sale inválida.
- La policía disparaba a V aunque la ayudara en una redada: la banda nacía neutral, así que
  atacarla contaba como delito.
- No se cobraba la recompensa si el Némesis huía a un sitio inalcanzable en mitad de la redada.
- Los mensajes de la policía hablan de "eurodólares" (oficial), no de "eddies" (jerga callejera).
- Se quitó el aviso en pantalla de la recompensa, que repetía lo que ya decía el SMS. Solo sale
  si el SMS no se puede mandar.

### Aviso
- La v1.0.0 publicada en Nexus incluía la ventana de debug completa de CET. Esta versión la
  quita del zip de release.
