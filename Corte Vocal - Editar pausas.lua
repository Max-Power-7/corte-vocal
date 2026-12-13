-- Acción independiente para REAPER 7. Usa el JSFX de la primera toma o pista como punto de partida.
local r = reaper
local proyecto = r.EnumProjects(-1)
local titulo = "Corte Vocal - Editar pausas"
local hz, ventana, lote = 24000, 240, 12000
local valor = r.GetMediaItemInfo_Value
local cfg = { -48, 0, -30, 200, 20, 0, 0 }
local pistas = r.CountSelectedMediaItems(proyecto) == 0
local estado, trabajo, acceso, listo, mensaje, origen
local eps = 0.000001

--- Lee los controles originales, incluso si el usuario renombró la instancia.
local function leerFX(objeto, tipo)
    if not objeto then return false end
    for i = 0, r[tipo .. "GetCount"](objeto) - 1 do
        local _, id = r[tipo .. "GetNamedConfigParm"](objeto, i, "fx_ident")
        if id and id:match("CorteVocal%.jsfx$") then
            for _, j in ipairs({1, 2, 3, 4, 5, 7}) do
                cfg[j] = math.floor(r[tipo .. "GetParam"](objeto, i, j - 1) + 0.5)
            end
            return true
        end
    end
    return false
end

--- Carga una configuración común para todas las tomas del análisis.
local function cargar()
    local item = not pistas and r.GetSelectedMediaItem(proyecto, 0)
    local pista = item and r.GetMediaItemTrack(item) or r.GetSelectedTrack(proyecto, 0)
    if item and leerFX(r.GetActiveTake(item), "TakeFX_") then
        origen = "Ajustes de la primera toma"
    elseif leerFX(pista, "TrackFX_") then
        origen = "Ajustes de la primera pista"
    else
        origen = "Ajustes iniciales"
    end
end

--- Cierra la lectura al cancelar, cambiar de proyecto o terminar una toma.
local function cerrar()
    if acceso then
        r.DestroyAudioAccessor(acceso)
        acceso = nil
    end
end

--- Descarta un análisis que ya no corresponde al proyecto o a los controles.
local function limpiar(texto)
    cerrar()
    estado, trabajo, listo, mensaje = nil, nil, nil, texto
end

--- Protege las fuentes que no se pueden recortar como una toma de voz independiente.
local function apta(item, toma)
    return toma and not r.TakeIsMIDI(toma) and valor(item, "C_LOCK") & 1 == 0
        and valor(item, "B_MUTE") == 0 and valor(item, "B_ALLTAKESPLAY") == 0
        and valor(item, "I_GROUPID") == 0 and valor(item, "D_LENGTH") > 0
end

--- Agrupa por pista. Un ítem ajeno o protegido separa dos grupos de compactación.
local function recoger()
    local s = { items = {}, total = 0, leido = 0, cortes = 0, quitado = 0, huecos = 0,
        omitidos = 0, multiples = 0, completos = 0, aire = 0, version = r.GetProjectStateChangeCount(proyecto) }
    local elegidas = {}
    if pistas then
        for i = 0, r.CountSelectedTracks(proyecto) - 1 do
            elegidas[r.GetSelectedTrack(proyecto, i)] = true
        end
    else
        for i = 0, r.CountSelectedMediaItems(proyecto) - 1 do
            local item = r.GetSelectedMediaItem(proyecto, i)
            elegidas[r.GetMediaItemTrack(item)] = true
        end
    end

    for pista in pairs(elegidas) do
        local anterior, extremo, protegido = nil, -math.huge, -math.huge
        local libre = r.GetMediaTrackInfo_Value(pista, "I_FREEMODE") ~= 0
        for i = 0, r.CountTrackMediaItems(pista) - 1 do
            local item = r.GetTrackMediaItem(pista, i)
            local seleccionado = pistas or r.IsMediaItemSelected(item)
            local toma = r.GetActiveTake(item)
            local pos, largo = valor(item, "D_POSITION"), valor(item, "D_LENGTH")
            if seleccionado and apta(item, toma) then
                local dato = { item = item, pista = pista, toma = toma, pos = pos, largo = largo, cortes = {},
                    ancla = anterior and anterior.ancla or pos }
                if libre or pos < extremo - eps or pos < protegido - eps then s.solapado = true end
                if anterior then s.huecos = s.huecos + math.max(0, pos - anterior.pos - anterior.largo) end
                if r.CountTakes(item) > 1 then s.multiples = s.multiples + 1 end
                s.items[#s.items+1] = dato
                s.total = s.total + largo
                extremo = math.max(extremo, pos + largo)
                anterior = dato
            else
                if seleccionado then s.omitidos = s.omitidos + 1 end
                if pos < extremo - eps then s.solapado = true end
                protegido = math.max(protegido, pos + largo)
                anterior = nil
            end
        end
    end
    assert(#s.items > 0, "Selecciona audio sin bloqueo, sin grupo y sin silenciar.")
    return s
end

--- Calcula RMS y dispersión de cruces por cero, sin cancelar canales en contrafase.
local function medir(buffer, inicio, fin, paso)
    local potencia, cruces, suma, cuadrados = 0, 0, 0, 0
    local previo, ultimo
    for i = inicio, fin, paso do
        local v = buffer[i]
        potencia = potencia + v*v
        if previo and (v >= 0) ~= (previo >= 0) then
            if ultimo then
                local d = i - ultimo
                cruces, suma, cuadrados = cruces + 1, suma + d, cuadrados + d*d
            end
            ultimo = i
        end
        previo = v
    end
    return potencia, cruces >= 14 and cruces * cuadrados > 1.18 * suma * suma
end

--- Reduce cada pausa a sus límites editables y conserva los márgenes contiguos a la voz.
local function pausa(d, inicio, fin, aire)
    local margen = cfg[5] / 1000
    local minimo = math.max(cfg[4] / 1000, 2*margen + 0.01)
    if fin - inicio + eps < minimo then return end
    local a = inicio > eps and inicio + margen or 0
    local b = fin < d.largo - eps and fin - margen or d.largo
    d.cortes[#d.cortes+1] = { a, b }
    estado.cortes = estado.cortes + 1
    if a == 0 and b == d.largo then estado.completos = estado.completos + 1 end
    estado.quitado = estado.quitado + b - a
    if aire then estado.aire = estado.aire + 1 end
end

--- Lee por bloques, antes de los FX. Solo acumula los límites de las pausas confirmadas.
local function analizarToma(d)
    local fuente = r.GetMediaItemTake_Source(d.toma)
    local canales = fuente and r.GetMediaSourceNumChannels(fuente) or 0
    assert(canales == 1 or canales == 2, "Usa tomas de audio mono o estéreo con el medio disponible.")
    acceso = assert(r.CreateTakeAudioAccessor(d.toma), "No se pudo leer la toma.")
    local base = r.GetAudioAccessorStartTime(acceso)
    assert(r.GetAudioAccessorEndTime(acceso) - base + 0.001 >= d.largo,
        "La toma no cubre todo el ítem. Revisa el medio o consolida esa toma.")
    local buffer = r.new_array(lote * canales)
    local umbral, techo = 10^(cfg[1]/10), 10^(cfg[3]/10)
    local muestras = math.floor(d.largo * hz + 0.5)
    local inicio, aire, leido

    for offset = 0, muestras - 1, lote do
        local cantidad = math.min(lote, muestras-offset)
        buffer.clear()
        local resultado = r.GetAudioAccessorSamples(acceso, hz, canales, base + offset/hz, cantidad, buffer)
        assert(resultado >= 0, "Falló la lectura. Revisa el archivo de audio.")
        leido = leido or resultado == 1
        local datos = buffer.table(1, cantidad*canales)
        for j = 0, cantidad - 1, ventana do
            local n = math.min(ventana, cantidad-j)
            local t = (offset+j)/hz
            local desde, hasta = j*canales + 1, (j+n)*canales
            local p, difuso = medir(datos, desde, hasta, canales)
            if canales == 2 then
                local q, otro = medir(datos, desde+1, hasta, canales)
                if q > p then p, difuso = q, otro end
            end
            local potencia = p/n
            local soplo = cfg[2] == 1 and potencia >= umbral and potencia < techo and difuso
            if potencia < umbral or soplo then
                inicio, aire = inicio or t, aire or soplo
            elseif inicio then
                pausa(d, inicio, t, aire)
                inicio, aire = nil, false
            end
        end

        estado.leido = estado.leido + cantidad/hz
        coroutine.yield()
    end
    assert(leido and not r.AudioAccessorStateChanged(acceso), "Audio vacío, desconectado o modificado. Revisa la toma.")
    cerrar()
    if inicio then pausa(d, inicio, d.largo, aire) end
end

--- Recorre las tomas sin modificar los ítems hasta que se aplique el resultado.
local function analizar()
    assert(cfg[2] == 0 or cfg[3] > cfg[1], "Para quitar respiraciones, sube el techo por encima del umbral.")
    estado = recoger()
    for i, d in ipairs(estado.items) do
        estado.actual = i
        analizarToma(d)
    end
    assert(estado.quitado < estado.total - eps, "Todo quedaría en silencio. Baja el umbral y vuelve a analizar.")
    listo = true
end

--- Comprueba que la selección, los medios y la pestaña siguen siendo los del análisis.
local function vigente()
    return r.EnumProjects(-1) == proyecto and estado.version == r.GetProjectStateChangeCount(proyecto)
end

--- Ajusta solo los bordes nuevos para evitar chasquidos sin imponer un hueco entre ítems.
local function fundir(item, lado)
    local largo = valor(item, "D_LENGTH")
    r.SetMediaItemInfo_Value(item, "D_FADE"..lado.."LEN_AUTO", 0)
    r.SetMediaItemInfo_Value(item, "D_FADE"..lado.."LEN", math.min(0.004, largo/3))
end

--- Corta de derecha a izquierda para conservar las referencias y los offsets originales.
local function cortar(d)
    local partes, izq = {}, d.item
    for i = #d.cortes, 1, -1 do
        local a, b = table.unpack(d.cortes[i])
        if b < d.largo-eps then
            local der = assert(r.SplitMediaItem(izq, d.pos+b), "No se pudo dividir el final de la pausa.")
            fundir(der, "IN")
            partes[#partes+1] = der
        end
        local quitar = izq
        if a > eps then
            quitar = assert(r.SplitMediaItem(izq, d.pos+a), "No se pudo dividir el inicio de la pausa.")
            fundir(izq, "OUT")
        else
            izq = nil
        end
        assert(r.DeleteTrackMediaItem(d.pista, quitar), "No se pudo eliminar la pausa.")
    end
    if izq then partes[#partes+1] = izq end
    return partes
end

--- Concatena en orden cronológico por grupo, sin tocar el resto de pistas ni el audio fuente.
local function editar()
    local pista, ancla, cursor
    for _, d in ipairs(estado.items) do
        local partes = cortar(d)
        if cfg[7] == 1 then
            if pista ~= d.pista or ancla ~= d.ancla then
                pista, ancla, cursor = d.pista, d.ancla, d.ancla
            end
            for i = #partes, 1, -1 do
                local item = partes[i]
                if math.abs(valor(item, "D_POSITION") - cursor) > eps then
                    assert(r.SetMediaItemPosition(item, cursor, false), "No se pudo mover un fragmento.")
                end
                cursor = cursor + valor(item, "D_LENGTH")
            end
        end
    end
end

--- Abre un único punto de deshacer y revierte una edición interrumpida.
local function aplicar()
    if not listo or not vigente() then return limpiar("El proyecto cambió. Vuelve a analizar.") end
    if r.GetPlayStateEx(proyecto) ~= 0 then return r.ShowMessageBox("Detén la reproducción antes de aplicar.", titulo, 0) end
    if cfg[7] == 1 and estado.solapado then return end
    local etiqueta = titulo .. (cfg[7] == 1 and " y juntar" or " sin mover")
    r.Undo_BeginBlock2(proyecto)
    r.PreventUIRefresh(1)
    local ok, err = pcall(editar)
    r.PreventUIRefresh(-1)
    r.Undo_EndBlock2(proyecto, etiqueta, -1)
    if not ok then
        local revertido = r.GetProjectStateChangeCount(proyecto) ~= estado.version
            and r.Undo_CanUndo2(proyecto) == etiqueta and r.Undo_DoUndo2(proyecto) ~= 0
        limpiar(tostring(err) .. (revertido and " Se revirtió la edición." or " Revisa la edición."))
    else
        limpiar("Edición aplicada. Puedes deshacerla completa con Ctrl+Z.")
    end
    r.UpdateArrange()
end

local fondo, blanco, gris, verde, naranja = 0x111923, 0xf0f4fb, 0xa9bccd, 0x56e1c1, 0xffb866
local escala, x, y, pulsado, previo, arrastre, rueda

--- Convierte un color de la paleta compartida con el JSFX.
local function color(c)
    gfx.set(((c >> 16) & 255)/255, ((c >> 8) & 255)/255, (c & 255)/255, 1)
end

--- Dibuja una zona del panel a la escala de la ventana.
local function caja(px, py, ancho, alto, c)
    color(c)
    gfx.rect(px*escala, py*escala, ancho*escala, alto*escala, 1)
end

--- Muestra una línea, acotada al ancho disponible.
local function texto(px, py, ancho, str, c, fuente, alineacion)
    gfx.setfont(fuente or 1)
    color(c or blanco)
    gfx.x, gfx.y = px*escala, py*escala
    gfx.drawstr(str, 4 | (alineacion or 0), (px+ancho)*escala, (py+26)*escala)
end

--- Detecta el ratón respecto de las coordenadas del diseño.
local function dentro(px, py, ancho, alto)
    return x >= px and x < px+ancho and y >= py and y < py+alto
end

--- Distingue el primer clic de una pulsación mantenida.
local function boton(px, py, ancho, nombre, activo, habilitado)
    local sobre = dentro(px, py, ancho, 34)
    local habil = habilitado ~= false
    caja(px, py, ancho, 34, activo and verde or (sobre and habil and 0x405064 or 0x293748))
    texto(px, py+4, ancho, nombre, activo and fondo or (habil and blanco or gris), 2, 1)
    return sobre and pulsado and habil
end

--- Edita parámetros comunes a todas las tomas e invalida solamente el análisis anterior.
local function control(px, py, id, nombre, minimo, maximo, paso, unidad)
    local sobre = dentro(px-4, py+20, 322, 25)
    if sobre and pulsado then arrastre = id end
    local v = cfg[id]
    if arrastre == id then
        v = minimo + paso*math.floor(0.5 + (x-px)/314*(maximo-minimo)/paso)
    elseif sobre and rueda ~= 0 then
        v = v + (rueda > 0 and paso or -paso)
    end
    v = math.min(maximo, math.max(minimo, v))
    if cfg[id] ~= v then
        cfg[id] = v
        limpiar()
    end
    texto(px, py, 230, nombre, blanco, 2)
    texto(px+224, py, 90, v.." "..unidad, verde, 2, 2)
    local ancho = 314*(v-minimo)/(maximo-minimo)
    caja(px, py+31, 314, 4, 0x405064)
    caja(px, py+31, ancho, 4, verde)
    color(verde)
    gfx.circle((px+ancho)*escala, (py+33)*escala, 6*escala, 1)
end

--- Da formato de reloj a las duraciones acumuladas, sin envolver las horas.
local function tiempo(seg)
    local decimas = math.floor(seg*10+0.5)
    return ("%d:%02d:%02d.%d"):format(decimas//36000, decimas//600%60, decimas//10%60, decimas%10)
end

--- Dibuja una línea temporal de la duración analizada. Ámbar representa el audio a retirar.
local function mapa()
    local anterior = 0
    caja(30, 385, 660, 11, verde)
    for _, d in ipairs(estado.items) do
        for _, corte in ipairs(d.cortes) do
            local px = 30 + (anterior+corte[1])*660/estado.total
            caja(px, 385, math.max(1,(corte[2]-corte[1])*660/estado.total), 11, naranja)
        end
        anterior = anterior + d.largo
    end
end

--- Resume el alcance de los cortes y separa el audio retirado de los huecos existentes.
local function resumen()
    caja(20, 320, 680, 122, 0x09121b)
    if trabajo and estado then
        local progreso = math.min(1, estado.leido/estado.total)
        texto(30, 333, 660, ("Analizando ítem %d de %d    /    %.1f %%"):format(
            estado.actual, #estado.items, 100*progreso), verde, 2)
        caja(30, 374, 660, 8, 0x405064)
        caja(30, 374, 660*progreso, 8, verde)
        texto(30, 399, 660, "Puedes cancelar sin cambiar el proyecto.", gris)
    elseif listo then
        local juntar = cfg[7] == 1
        local bloqueado = juntar and estado.solapado
        local cambios = estado.cortes > 0 or (juntar and estado.huecos > eps)
        texto(30, 326, 660, ("%d ítems   ·   %d pausas   ·   %d con posible aire   ·   %d omitidos"):format(
            #estado.items, estado.cortes, estado.aire, estado.omitidos), blanco, 2)
        texto(30, 352, 660, ("Quitar: %s   /   Ítems completos: %d   /   Cerrar huecos: %s"):format(
            tiempo(estado.quitado), estado.completos, tiempo(juntar and estado.huecos or 0)), naranja)
        mapa()
        local aviso = "Ámbar: audio a retirar. Verde: audio que se conserva."
        if estado.multiples > 0 then aviso = "La toma activa define los cortes de todas las alternativas de cada ítem." end
        if not cambios then aviso = "No hay pausas ni huecos que editar con estos ajustes." end
        if bloqueado then aviso = "Hay solapamientos o carriles. Usa Conservar tiempos o selecciona otra pista." end
        texto(30, 404, 660, aviso, bloqueado and naranja or gris)
        return cambios and not bloqueado
    else
        texto(30, 330, 660, mensaje or "Analiza primero. El proyecto se modifica solo al aplicar.", mensaje and naranja or verde, 2)
        texto(30, 361, 660, "La toma activa guía los cortes. Se omiten MIDI, grupos e ítems bloqueados o silenciados.", gris)
        texto(30, 394, 660, "El margen protege cada palabra. Usa 0 ms si quieres un corte al límite del umbral.", gris)
    end
    return false
end

--- Presenta los ajustes de la acción. Juntar solo altera posiciones y reutiliza el análisis.
local function panel()
    local nueva = math.min(gfx.w/720, gfx.h/536)
    if nueva <= 0 then return end
    if nueva ~= escala then
        escala = nueva
        gfx.setfont(1,"Segoe UI",math.max(8,math.floor(16*escala)))
        gfx.setfont(2,"Segoe UI",math.max(8,math.floor(17*escala)),string.byte("b"))
        gfx.setfont(3,"Segoe UI",math.max(8,math.floor(23*escala)),string.byte("b"))
    end
    x, y = gfx.mouse_x/escala, gfx.mouse_y/escala
    local abajo = gfx.mouse_cap & 1 == 1
    pulsado, previo = abajo and not previo, abajo
    if not abajo then arrastre = nil end
    rueda, gfx.mouse_wheel = gfx.mouse_wheel, 0
    caja(0, 0, 720, 536, fondo)
    texto(20, 13, 350, "Editar pausas", blanco, 3)
    texto(355, 13, 345, origen, gris, 1, 2)

    texto(20, 55, 128, "Procesar", blanco, 2)
    if boton(155, 51, 223, "Ítems seleccionados", not pistas) and pistas then
        pistas = false
        limpiar()
        cargar()
    end
    if boton(382, 51, 318, "Pistas seleccionadas completas", pistas) and not pistas then
        pistas = true
        limpiar()
        cargar()
    end
    control(26, 96, 1, "Umbral de silencio", -80, -15, 1, "dB")
    control(380, 96, 3, "Techo de respiración", -60, -15, 1, "dB")
    control(26, 148, 4, "Pausa mínima", 60, 800, 10, "ms")
    control(380, 148, 5, "Margen por lado", 0, 100, 10, "ms")
    texto(20, 207, 135, "Respiraciones", blanco, 2)
    if boton(155, 203, 143, "Mantener", cfg[2] == 0) and cfg[2] ~= 0 then
        cfg[2] = 0
        limpiar()
    end
    if boton(302, 203, 128, "Quitar", cfg[2] == 1) and cfg[2] ~= 1 then
        cfg[2] = 1
        limpiar()
    end
    texto(437, 207, 263, "Detección aproximada del aire", gris, 1, 2)
    texto(20, 251, 135, "Posición", blanco, 2)
    if boton(155, 247, 223, "Conservar tiempos", cfg[7] == 0) then cfg[7] = 0 end
    if boton(382, 247, 318, "Juntar tomas sin huecos", cfg[7] == 1) then cfg[7] = 1 end
    texto(20, 284, 680, cfg[7] == 1 and "Cada pista se acorta por separado. Las demás pistas y el video no se mueven."
        or "Se conserva la posición original de cada fragmento para mantener la sincronía.", gris)

    local disponible = resumen()
    if boton(20, 458, 200, trabajo and "Cancelar análisis" or "Analizar", not listo) then
        if trabajo then
            limpiar("Análisis cancelado.")
        else
            limpiar()
            trabajo = coroutine.create(analizar)
        end
    elseif boton(228, 458, 266, cfg[7] == 1 and "Aplicar y juntar" or "Aplicar cortes", disponible, disponible)
        and disponible then
        aplicar()
    end
    texto(500, 462, 200, "Deshacer: Ctrl+Z", gris, 1, 2)
    texto(20, 502, 680, "Jean Paul Luna Flores    /    OpenCode · GPT-6.3 Astra", gris)
    gfx.update()
end

--- Reparte el análisis entre ciclos de REAPER para no bloquear la interfaz en charlas largas.
local function ciclo()
    local tecla = gfx.getchar()
    if tecla < 0 or tecla == 27 or r.EnumProjects(-1) ~= proyecto then
        cerrar()
        gfx.quit()
        return
    end
    if estado and not vigente() then limpiar("El proyecto cambió. Vuelve a analizar.") end
    if trabajo then
        local fin = r.time_precise()+0.014
        repeat
            local ok, err = coroutine.resume(trabajo)
            if not ok then
                limpiar(tostring(err):gsub("^.-:%d+: ", ""))
            elseif coroutine.status(trabajo) == "dead" then
                trabajo = nil
            end
        until not trabajo or r.time_precise() >= fin
    end
    panel()
    r.defer(ciclo)
end

cargar()
r.atexit(cerrar)
gfx.init(titulo, 720, 536)
r.defer(ciclo)
