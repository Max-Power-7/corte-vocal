# Corte Vocal

Limpieza de pausas y respiraciones para locución, doblaje y podcast en REAPER 7. Versión 0.1.0. Puedes usar el **JSFX** para escuchar la limpieza sin editar la sesión o la **acción Lua** para cortar el material en la línea de tiempo. Son independientes.

![Panel de Corte Vocal con una señal de prueba](docs/panel.png)

## Instalación

1. En Windows ejecuta `instalar.cmd`. Para otras instalaciones, abre la carpeta de recursos desde **Options → Show REAPER resource path in explorer/finder**. Copia `CorteVocal.jsfx` en `Effects/JPL/` y `Corte Vocal - Editar pausas.lua` en `Scripts/JPL/`.
2. Abre el navegador de FX, presiona **F5** y busca **Corte Vocal**. Agrégalo como efecto de pista o de toma.
3. Una sola vez, abre **Actions → Show action list → New action → Load ReaScript** y carga `Scripts/JPL/Corte Vocal - Editar pausas.lua`. Puedes asignarle un atajo. Si ya cargaste la acción, las actualizaciones en la misma ruta no requieren registrarla otra vez.

## Escuchar sin cortar

1. Reproduce una frase con ambiente entre palabras. Empieza con el umbral en **−48 dB RMS**. Si queda estática, súbelo hacia −44 dB. Si se pierden palabras suaves, bájalo hacia −55 dB.
2. **Mantener** conserva las respiraciones por encima del umbral. **Quitar** también busca ruido de aire entre ese nivel y el techo de respiración. Al bajar el techo de −30 a −36 dB se eliminan menos sonidos. La detección es aproximada: puede confundir susurros y consonantes con aire.
3. Prueba **Solo lo quitado** para comprobar si se pierden sílabas. Vuelve a **Limpio** al terminar. El gráfico muestra siete segundos: verde para señal, ámbar para posible aire y gris para audio silenciado.

El efecto actúa entre frases. Para un zumbido debajo de la voz usa un reductor de ruido continuo como Huella Limpia. La anticipación inicial de 220 ms se compensa al reproducir; desactiva el efecto si necesitas monitorear sin ese retardo mientras grabas.

## Cortar y, opcionalmente, juntar

1. Selecciona uno o más ítems de audio, o selecciona las pistas que quieres procesar. Ejecuta **Corte Vocal - Editar pausas**. Elige **Ítems seleccionados** o **Pistas seleccionadas completas**. Se usa toda la extensión de los ítems, no la selección de tiempo.
2. Si tienes el JSFX, la acción lee los ajustes de la primera toma o, en su defecto, de la primera pista. Puedes cambiarlos en la acción sin alterar el JSFX. El análisis de los archivos es previo a los FX.
3. Pulsa **Analizar**. Revisa las pausas, los ítems que se quitarían completos y el tiempo total de audio a retirar. La barra indica qué se conserva y qué se quitará. Puedes cancelar durante el análisis.
4. **Conservar tiempos** deja cada fragmento en su posición. **Juntar tomas sin huecos** coloca el primer fragmento al inicio del primer ítem y los siguientes exactamente al final del anterior, incluso si había huecos previos. Puedes cambiar la opción tras analizar. Cada fragmento sigue siendo editable.
5. Detén la reproducción y pulsa **Aplicar cortes** o **Aplicar y juntar**. **Ctrl+Z** deshace la operación completa. Los archivos originales permanecen intactos.

| Uso | Pausa mínima | Margen por lado | Posición |
| --- | ---: | ---: | --- |
| Doblaje sincronizado | 200 ms | 20 ms | Conservar tiempos |
| Recopilar intentos de una toma | 300 ms | 0–10 ms | Juntar |
| Podcast de una voz | 450 ms | 60 ms | Juntar |

Con un margen de 20 ms, los ítems se tocan, pero cada uno conserva hasta 20 ms de ambiente junto a la frase. Para quitar también ese margen, elige **0 ms**. Para varios micrófonos sincronizados, conserva los tiempos: la compactación es independiente por pista.

## Alcance

- Admite mono y estéreo. Si un ítem tiene tomas alternativas, se analiza la activa y el corte afecta al ítem con todas sus alternativas.
- Los ítems sin seleccionar, bloqueados, agrupados, silenciados, MIDI o con reproducción simultánea de tomas separan grupos de compactación. No se compactan ítems superpuestos ni pistas en carriles o posición libre.
- La acción mueve ítems de audio. No desplaza marcadores, video ni automatización de pista. Si el proyecto cambia durante el análisis, vuelve a analizar.

Idea y desarrollo: Jean Paul Luna Flores. Asistencia: OpenCode · GPT-6.3 Astra. [Detalles técnicos y pruebas](docs/continuidad.md).
