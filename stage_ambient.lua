--==============================================================================
-- STAGE AMBIENT SOUND GLOBAL - Ikemen GO Nightly / Dev 2026 / by ZMugens
-- Lua 5.4
--
-- CONFIGURACAO SIMPLIFICADA:
--   * O modulo funciona em TODOS os cenarios.
--   * Procura automaticamente "NomeDoStage.snd" ao lado de "NomeDoStage.def".
--   * Usa sempre a animacao [Begin Action 5000] do arquivo .def.
--   * Le automaticamente os frames, duracoes e Loopstart da Action 5000.
--   * Voce so precisa cadastrar os frames e os indices do .snd em EVENTS.
--   * Interrompe os sons deste modulo ao terminar o round.
--
-- EXEMPLO:
--   stages/KOF_Aqueduct.def -> stages/KOF_Aqueduct.snd
--   stages/KOF_Stadium.def  -> stages/KOF_Stadium.snd
--
-- IMPORTANTE:
--   Os indices group/number precisam existir em CADA arquivo .snd.
--   O contador de frames e uma linha do tempo paralela. O motor nao expoe
--   uma funcao documentada para consultar o frame interno atual do BG.
--==============================================================================

StageAmbientSound = StageAmbientSound or {}

local CFG = {
    enabled = true,
    sndExtension = ".snd",
    actionNo = 5000,

    -- CADASTRE AQUI TODOS OS CENARIOS.
    -- Use o nome do arquivo DEF sem a extensao, em letras minusculas.
    -- Cada cenario pode ter seus proprios eventos.
    --
    -- Exemplo:
    -- ["kof_aqueduct"] = {
    --     sndFile = "KOF_Aqueduct.snd", -- opcional; se omitido, usa NomeDoStage.snd
    --     events = {
    --         {frame = 10, group = 0, number = 1, volume = 70},
    --         {frame = 60, group = 0, number = 0, volume = 85},
    --     },
    -- },
    --
    -- "frame" = frame da Action 5000 (comeca em 0)
    -- "group" = grupo do som dentro do .snd
    -- "number" = numero do som dentro do grupo
    -- "volume" = 0 a 100
    -- "pan" = -100 (esquerda) a 100 (direita), opcional

    STAGES = {
        ["kof_aqueduct"] = {
            sndFile = "KOF_Aqueduct.snd",
            events = {
                {frame = 10, group = 0, number = 1, volume = 70},
                {frame = 60, group = 0, number = 0, volume = 85},
            },
        },

        ["kof_ruins"] = {
            sndFile = "KOF_Ruins.snd",
            events = {
                {frame = 20, group = 0, number = 0, volume = 90},
				{frame = 70, group = 0, number = 1, volume = 90},
            },
        },
		
		["kof_southtown"] = {
            sndFile = "KOF_Southtown.snd",
            events = {
                {frame = 30, group = 0, number = 0, volume = 70},
				{frame = 80, group = 0, number = 1, volume = 90},
            },
        },

        -- Copie este bloco para cadastrar outros cenarios:
        -- ["nome_do_stage"] = {
        --     sndFile = "nome_do_stage.snd",
        --     events = {
        --         {frame = 15, group = 0, number = 0, volume = 80},
        --         {frame = 45, group = 0, number = 1, volume = 70},
        --     },
        -- },
    },
}

local runtime = {
    stageKey = nil,
    stageDef = nil,
    stageConfig = nil,
    events = {},
    snd = nil,
    animation = nil,
    tick = 0,
    warned = false,
    lastFrame = nil,
    firedOnce = {},
    activeSounds = {},
    roundStopped = false,
}

local function log(message)
    print("[Stage Ambient Sound] " .. tostring(message))
end

local function normalizePath(path)
    return tostring(path or ""):gsub("\\", "/")
end

local function basenameWithoutExtension(path)
    local name = normalizePath(path):match("([^/]+)$") or path
    return name:gsub("%.[^%.]+$", "")
end

local function getCurrentStageInfo()
    if type(getStageNo) ~= "function" or type(getStageInfo) ~= "function" then
        return nil
    end

    local okNo, stageNo = pcall(getStageNo)
    if not okNo or type(stageNo) ~= "number" or stageNo <= 0 then
        return nil
    end

    local okInfo, info = pcall(getStageInfo, stageNo)
    if not okInfo or type(info) ~= "table" or type(info.def) ~= "string" then
        return nil
    end

    return info
end

local function resolveFile(path)
    path = normalizePath(path)

    if type(searchFile) == "function" then
        local ok, found = pcall(searchFile, path, {""})
        if ok and type(found) == "string" and found ~= "" then
            return found
        end
    end

    return path
end

local function readAction5000(defPath)
    if type(io) ~= "table" or type(io.open) ~= "function" then
        log("A leitura de arquivos (io.open) nao esta disponivel neste build.")
        return nil
    end

    local resolved = resolveFile(defPath)
    local okOpen, file = pcall(io.open, resolved, "r")
    if not okOpen or file == nil then
        log("Nao foi possivel abrir o DEF para ler a Action " .. CFG.actionNo .. ": " .. resolved)
        return nil
    end

    local inAction = false
    local durations = {}
    local loop = false

    for line in file:lines() do
        local clean = line:gsub(";.*$", "")
        local section = clean:match("^%s*%[%s*(.-)%s*%]%s*$")

        if section then
            local actionNumber = section:match("^[Bb][Ee][Gg][Ii][Nn]%s+[Aa][Cc][Tt][Ii][Oo][Nn]%s+([%-]?%d+)")
            inAction = actionNumber ~= nil and tonumber(actionNumber) == CFG.actionNo
        elseif inAction then
            local trimmed = clean:match("^%s*(.-)%s*$")
            if trimmed ~= "" then
                if trimmed:lower():match("^loopstart") then
                    loop = true
                else
                    local fields = {}
                    for field in (trimmed .. ","):gmatch("(.-),") do
                        fields[#fields + 1] = field:match("^%s*(.-)%s*$")
                    end

                    -- Formato padrao de frame: group, image, x, y, duration, ...
                    local duration = tonumber(fields[5])
                    if duration ~= nil then
                        if duration < 1 then duration = 1 end
                        durations[#durations + 1] = duration
                    end
                end
            end
        end
    end

    file:close()

    if #durations == 0 then
        log("Action " .. CFG.actionNo .. " nao encontrada ou sem frames validos em " .. resolved)
        return nil
    end

    log("Action " .. CFG.actionNo .. " lida: " .. #durations ..
        " frames; Loopstart=" .. tostring(loop))
    return {
        frameCount = #durations,
        frameDurations = durations,
        loop = loop,
    }
end

local function loadStageSound(info, stageConfig)
    local defPath = normalizePath(info.def)
    local sndPath = defPath:gsub("%.[dD][eE][fF]$", CFG.sndExtension)

    -- sndFile e opcional. Quando informado, e resolvido na mesma pasta do DEF.
    if type(stageConfig) == "table" and type(stageConfig.sndFile) == "string"
        and stageConfig.sndFile ~= "" then
        local folder = defPath:match("^(.*[/])")
        sndPath = (folder or "") .. stageConfig.sndFile
    end

    local resolved = resolveFile(sndPath)

    if type(sndNew) ~= "function" then
        log("Funcao sndNew indisponivel.")
        return nil
    end

    local ok, snd = pcall(sndNew, resolved)
    if not ok or snd == nil then
        log("Nao foi possivel carregar o SND: " .. resolved)
        return nil
    end

    log("SND carregado: " .. resolved)
    return snd
end

local function resetRuntime(info, stageKey, stageConfig)
    runtime.stageKey = stageKey
    runtime.stageDef = normalizePath(info.def)
    runtime.stageConfig = stageConfig
    runtime.events = (type(stageConfig) == "table" and type(stageConfig.events) == "table")
        and stageConfig.events or {}
    runtime.snd = nil
    if type(stageConfig) == "table" then
        runtime.snd = loadStageSound(info, stageConfig)
    end
    runtime.animation = readAction5000(info.def)
    runtime.tick = 0
    runtime.warned = false
    runtime.lastFrame = nil
    runtime.firedOnce = {}
    runtime.activeSounds = {}
    runtime.roundStopped = false
end

local function getFrameAtTick(animation, tick)
    if animation == nil then
        return nil, nil
    end

    local durations = animation.frameDurations or {}
    local count = animation.frameCount or #durations
    if count <= 0 then
        return nil, nil
    end

    local totalTicks = 0
    for i = 1, count do
        totalTicks = totalTicks + (tonumber(durations[i]) or 1)
    end

    if totalTicks <= 0 then
        return nil, nil
    end

    local localTick = tick
    local cycle = 0

    if animation.loop then
        cycle = math.floor(localTick / totalTicks)
        localTick = localTick % totalTicks
    elseif localTick >= totalTicks then
        return nil, nil
    end

    local elapsed = 0
    for frame = 1, count do
        local duration = tonumber(durations[frame]) or 1
        if duration < 1 then duration = 1 end

        if localTick >= elapsed and localTick < elapsed + duration then
            return frame - 1, cycle
        end
        elapsed = elapsed + duration
    end

    return nil, cycle
end

local function playEvent(event)
    if runtime.snd == nil or type(sndPlay) ~= "function" then
        return
    end

    local group = tonumber(event.group)
    local number = tonumber(event.number)
    if group == nil or number == nil then
        return
    end

    local volume = tonumber(event.volume) or 100
    local pan = tonumber(event.pan) or 0

    local ok, err = pcall(sndPlay, runtime.snd, group, number, volume, pan)
    if not ok then
        log("Erro ao reproduzir SND " .. group .. "." .. number .. ": " .. tostring(err))
    else
        runtime.activeSounds[tostring(group) .. ":" .. tostring(number)] = {
            group = group,
            number = number,
        }
    end
end

local function stopStageSounds()
    if runtime.snd == nil or type(sndStop) ~= "function" then
        runtime.activeSounds = {}
        return
    end

    for _, sound in pairs(runtime.activeSounds) do
        pcall(sndStop, runtime.snd, sound.group, sound.number)
    end
    runtime.activeSounds = {}
end

local function updateRoundState()
    local isRoundOver = false
    local isRoundStart = false

    if type(roundOver) == "function" then
        local ok, result = pcall(roundOver)
        isRoundOver = ok and result == true
    end

    if type(roundStart) == "function" then
        local ok, result = pcall(roundStart)
        isRoundStart = ok and result == true
    end

    if isRoundOver then
        if not runtime.roundStopped then
            stopStageSounds()
            runtime.roundStopped = true
            log("Round encerrado: sons ambientes interrompidos.")
        end
        return "stopped"
    end

    if isRoundStart and runtime.roundStopped then
        runtime.tick = 0
        runtime.lastFrame = nil
        runtime.firedOnce = {}
        runtime.activeSounds = {}
        runtime.roundStopped = false
        log("Novo round: linha do tempo reiniciada.")
    end

    return "running"
end

local function updateStageSounds()
    if not CFG.enabled then
        return
    end

    local info = getCurrentStageInfo()
    if info == nil then
        return
    end

    local stageKey = basenameWithoutExtension(info.def):lower()
    local stageConfig = CFG.STAGES[stageKey]

    if runtime.stageKey ~= stageKey or runtime.stageDef ~= normalizePath(info.def) then
        resetRuntime(info, stageKey, stageConfig)
    end

    if updateRoundState() == "stopped" then
        return
    end

    if type(runtime.stageConfig) ~= "table" then
        if not runtime.warned then
            log("Cenario " .. stageKey .. " ainda nao foi cadastrado em CFG.STAGES.")
            runtime.warned = true
        end
        runtime.tick = runtime.tick + 1
        return
    end

    if runtime.animation == nil then
        if not runtime.warned then
            log("Sem dados da Action " .. CFG.actionNo .. " para " .. stageKey ..
                ". Confira se o DEF pode ser lido e contem [Begin Action " .. CFG.actionNo .. "].")
            runtime.warned = true
        end
        runtime.tick = runtime.tick + 1
        return
    end

    if runtime.snd == nil then
        if not runtime.warned then
            log("SND indisponivel para " .. stageKey .. ". Esperado arquivo .snd ao lado do .def.")
            runtime.warned = true
        end
        runtime.tick = runtime.tick + 1
        return
    end

    local frame, cycle = getFrameAtTick(runtime.animation, runtime.tick)
    if frame ~= nil then
        if runtime.lastFrame ~= frame or (runtime.animation.loop and runtime.tick == 0) then
            for eventIndex, event in ipairs(runtime.events or {}) do
                if tonumber(event.frame) == frame then
                    local onceKey = tostring(cycle) .. ":" .. tostring(eventIndex)
                    if runtime.animation.loop or not runtime.firedOnce[onceKey] then
                        playEvent(event)
                        runtime.firedOnce[onceKey] = true
                    end
                end
            end
        end
        runtime.lastFrame = frame
    else
        runtime.lastFrame = nil
    end

    runtime.tick = runtime.tick + 1
end

function StageAmbientSound.update()
    updateStageSounds()
end

hook.add("launchFight.data", "stage_ambient_sound_global_inject", function(data)
    if type(data) ~= "table" then
        return
    end

    local call = "StageAmbientSound.update()"
    if type(data.lua) == "string" and data.lua ~= "" then
        if not data.lua:find("StageAmbientSound%.update%(%s*%)") then
            data.lua = data.lua .. "\n" .. call
        end
    else
        data.lua = call
    end
end)

log("Modulo global carregado. Action " .. CFG.actionNo ..
    " automatica; cadastre cada cenario em CFG.STAGES.")
