# Continuidad · 0.1.0

## Producto y decisiones

**Corte Vocal** es el nombre provisional por su función en edición de voz. Alternativas: **Pausa Justa**, por el control de la cadencia, y **Voz Continua**, por la unión de intentos. La marca del efecto se define en `desc:` del JSFX y el título de la acción en `titulo` de Lua. Los nombres técnicos de los archivos instalados deben ser estables.

El JSFX opera sobre audio; la edición de ítems necesita la API de REAPER y se realiza mediante la acción Lua. La instalación se limita al perfil local (`%APPDATA%\REAPER` en Windows). No hay compilación, base de datos, servicios externos ni variables de entorno adicionales.

## Señal y controles

1. Se mide la potencia media en ventanas de aproximadamente 10 ms y se usa la del canal más fuerte para conservar la imagen estéreo. La comparación se hace contra `10^(dB/10)`.
2. Bajo el umbral, la ventana es silencio. En **Quitar**, también se consideran candidatas las ventanas entre umbral y techo con al menos 14 intervalos entre cruces por cero y una varianza superior al 18 % del cuadrado de su media. Es una aproximación a ruido de aire no periódico; no es un clasificador entrenado de respiraciones.
3. La duración mínima efectiva es la mayor entre la solicitada y dos márgenes más 10 ms. El JSFX retiene el audio durante ese mínimo más dos ventanas. Con la pausa inicial de 200 ms son 10 560 muestras a 48 kHz. Cambiar el retardo reinicia los anillos. Hay fundidos de 4 ms en los bordes. El modo de escucha alterna señal, residuo y original con igual latencia.
4. Los parámetros 1 a 7 son umbral, respiraciones, techo, pausa mínima, margen por lado, escucha y preferencia de posición. Lua consulta índices desde cero y omite la escucha. Usa una configuración común y da prioridad al FX de la primera toma seleccionada sobre el de pista.

## Edición

1. Se captura la lista de ítems por pista y el contador de cambios del proyecto. Se excluyen ítems que no sean independientes. En una pista con ítems no elegibles se crean grupos separados para no saltarlos al compactar.
2. `CreateTakeAudioAccessor` lee la toma activa previa a FX, en lotes de hasta medio segundo a 24 kHz. Una corrutina cede el control a la interfaz y guarda únicamente los intervalos de corte. El JSFX trabaja a la frecuencia del proyecto, por lo que ambos detectores pueden diferir en sonidos de alta frecuencia, cerca de los umbrales o si hay otros efectos antes del JSFX.
3. El panel resume y dibuja el audio a retirar. Los huecos preexistentes se contabilizan aparte. Cambiar **Posición** no vuelve a leer el audio. Cambios de proyecto o del detector invalidan el análisis. Si todo el material se eliminaría, la acción se detiene.
4. Al aplicar, `SplitMediaItem` divide de derecha a izquierda. Se eliminan solo los intervalos señalados, con fundidos en los bordes nuevos. Al juntar, el cursor de cada grupo comienza en su primera posición y avanza la duración de cada fragmento. Se usa un solo bloque de deshacer y se intenta revertir ese bloque si ocurre un error. No se escriben archivos de audio.

## Validación y pendientes

- REAPER 7.86 x64, conversor por lotes, perfil aislado y señales sintéticas en contrafase a 48 kHz: el JSFX silenció estática baja y preservó un tono y una pausa de 100 ms. Al activar **Quitar**, retiró un bloque de ruido de banda ancha de 500 ms que se conservaba con **Mantener**. También se comprobó el residuo.
- Motor compatible ysfx: procesamiento estéreo, dibujo, latencia y tres modos de escucha a 44.1, 48 y 96 kHz. `panel.png` se generó con ese motor y una señal de prueba.
- Lua 5.4 con API de REAPER simulada: ocho escenarios de edición, incluidos recortes sin mover, unión exacta en dos pistas, huecos previos, exclusiones, respiración simulada, solapamiento, señal íntegramente bajo el umbral e invalidación por cambios del proyecto.
- La prueba integrada de Lua en la instancia temporal de REAPER agotó el tiempo sin confirmar la edición. Pendiente probar la acción en el programa con una copia de una sesión, comprobar **Ctrl+Z**, la lectura de FX por toma, las preferencias de fundido y el comportamiento perceptual en respiraciones, eses y susurros reales.
