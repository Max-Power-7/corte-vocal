# Convenciones de Corte Vocal

Aplican `../../AGENTS.md` y, si existe, `../../../AGENTS.md`.

- Mantener los índices de parámetros, el archivo `CorteVocal.jsfx` y la ruta `JPL/` para no romper instancias ni automatizaciones. La acción reconoce el identificador del archivo, no el nombre visible.
- El JSFX debe funcionar solo. La acción Lua debe funcionar sin extensiones, con o sin el JSFX. Conservar los mismos umbrales y unidades en ambos detectores.
- No editar la línea de tiempo durante el análisis. Aplicar cambios en un único bloque de deshacer y proteger los ítems que no participan.
- Usar proyectos y señales de prueba temporales. En un perfil aislado de REAPER, restringir `vstpath64` a una carpeta temporal antes del arranque para evitar escanear efectos de terceros.
- Revisar `docs/continuidad.md` al modificar el detector, el corte o el instalador.
