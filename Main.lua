
local FLIP_BOARD = false
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local HttpService = game:GetService("HttpService")
if type(_G.ChessBestStop) == "function" then pcall(_G.ChessBestStop) end
local sessionAlive = true
local ROCHESS_SESSION = tostring(tick()) .. ":" .. tostring(math.random(1, 1000000000))
_G.__ROCHESS_SESSION = ROCHESS_SESSION
_G.ChessBestStop = function() sessionAlive = false end
local DEVICE_ID = "anonymous"
pcall(function() DEVICE_ID = tostring(gethwid()) end)
if DEVICE_ID == "" or DEVICE_ID == "nil" then DEVICE_ID = "anonymous" end
local SCAN_DELAY = 0.04
local COLOR_DETECT_INTERVAL = 1.0
local SETTLE_DELAY = 0.025
local SETTLE_STABLE_SCANS = 3
local API_URL = "https://rochess-gateway.vercel.app/api/analyze"
local STATUS_URL = "https://rochess-gateway.vercel.app/api/health"
local STATUS_INTERVAL = 10
local API_KEY = "97ec8bdc25860afd5cde33a55b20cbf3"
local STRENGTH = "high"
local PLAY_STYLE = "standard"
local ENGINE = "stockfish"
local DEBUG_DETECTION = false
local SECOND_MOVE_ENABLED = true
local MAX_STOCKFISH = false
local SHOW_OUT_OF_TURN = false
local AUTO_MOVE = false
local AUTO_START_FILE = "rochess_auto_start.json"
local AUTO_START_AUTO_MOVE = false
pcall(function()
    if isfile(AUTO_START_FILE) then
        local saved = HttpService:JSONDecode(readfile(AUTO_START_FILE))
        AUTO_START_AUTO_MOVE = saved and saved.auto_start == true or false
    end
end)
AUTO_MOVE = AUTO_START_AUTO_MOVE
local AUTO_MOVE_HOTKEY = 114 -- F3 for Matcha iskeypressed
local autoMoveKeyWasDown = false
local AUTO_MOVE_DELAY_ENABLED = true
local AUTO_MOVE_DELAY_HOTKEY = 115 -- F4 for Matcha iskeypressed
local autoMoveDelayKeyWasDown = false
local lastGameOverCheck = 0
local gameOverCheckInterval = 0.25
local gameOverLatched = false
local AUTO_MOVE_ARROW_HOLD = 0.30
local AUTO_MOVE_CONFIRM_WAIT = 2.0
local AUTO_MOVE_MIN_DELAY = 0.35
local AUTO_MOVE_MAX_DELAY = 0.8
local queueState = {enabled=false, mode="Blitz", time="3|2", submitted=false, lastAttempt=0}
local analysisRefreshRequested = false
local lastMateNoticeKey = nil
local TARGET_ELO = nil
local OPENING_NAME = "Automatic"
local openingActive = false
local moveHistory = {}
local positionCounts = {}
local lastPlayedUci = nil
local lastProcessedMoveUci = nil
local lastProcessedMoveAt = 0
local lastRepetitionWarningKey = nil
local lastRepetitionWarningCount = 0
local openingRefreshRequested = false
local openingLines = {
    ["Italian Game"] = {"e2e4", "e7e5", "g1f3", "b8c6", "f1c4"},
    ["Sicilian Defense"] = {"e2e4", "c7c5", "g1f3", "d7d6"},
    ["French Defense"] = {"e2e4", "e7e6", "d2d4", "d7d5"},
    ["Caro-Kann Defense"] = {"e2e4", "c7c6", "d2d4", "d7d5"},
    ["Alien Gambit"] = {"e2e4", "c7c6", "d2d4", "d7d5", "b1c3", "d5e4", "c3e4", "g8f6", "e4g5", "h7h6", "g5f7", "e8f7", "g1f3"},
    ["Queen's Gambit"] = {"ad2d4", "d7d5", "c2c4"},
    ["King's Indian Defense"] = {"d2d4", "g8f6", "c2c4", "g7g6"},
    ["English Opening"] = {"c2c4", "e7e5", "b1c3", "g8f6"},
}
local PLAY_AS = "White" -- "White" or "Black"
local playAsUiReady = false
-- Auto-detect is the startup behavior; the UI intentionally exposes only
-- White and Black. Changing the combo switches to a manual override.
local AUTO_DETECT_COLOR = true
local colorManualOverride = false
local colorCandidate, colorCandidateCount
local lastPlayAsSelection = nil
local lastColorDetectAt = 0
local boardCenters = {}
local boardSquareObjects = {}
local cachedHintFolder
local cachedSpacing
local cachedRank1, cachedFile1
local arrows = {}
local startupSplash
local startupSplashSubtitle
local startupSplashDelayStatus
local startupSplashMenuHint
local startupSplashShiftHint
local startupSplashMateStatus

local function showAutoMoveSplash(enabled)
    pcall(function()
        if startupSplash then startupSplash:Remove() end
        if startupSplashSubtitle then startupSplashSubtitle:Remove() end
        if startupSplashDelayStatus then startupSplashDelayStatus:Remove() end
        if startupSplashMenuHint then startupSplashMenuHint:Remove() end
        if startupSplashShiftHint then startupSplashShiftHint:Remove() end
        if startupSplashMateStatus then startupSplashMateStatus:Remove() end
        startupSplash = Drawing.new("Text")
        startupSplashMateStatus = Drawing.new("Text")
        startupSplashSubtitle = Drawing.new("Text")
        startupSplashMenuHint = Drawing.new("Text")
        local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
        local x = viewport and math.max(420, viewport.X - 360) or 1450
        startupSplash.Text = enabled and "AUTO-MOVE ENABLED" or "AUTO-MOVE DISABLED"
        startupSplash.Position = Vector2.new(x, 110)
        startupSplash.Size = 28
        startupSplash.Color = enabled
            and Color3.fromRGB(40, 255, 95)
            or Color3.fromRGB(255, 70, 70)
        startupSplash.Outline = true
        startupSplash.Center = false
        startupSplash.Visible = true
        startupSplashMateStatus.Text = ""
        startupSplashMateStatus.Position = Vector2.new(x, 76)
        startupSplashMateStatus.Size = 22
        startupSplashMateStatus.Color = Color3.fromRGB(255, 220, 70)
        startupSplashMateStatus.Outline = true
        startupSplashMateStatus.Center = false
        startupSplashMateStatus.Visible = false
        startupSplashDelayStatus = Drawing.new("Text")
        startupSplashDelayStatus.Text = AUTO_MOVE_DELAY_ENABLED and "DELAY ON" or "DELAY OFF"
        startupSplashDelayStatus.Position = Vector2.new(x, 145)
        startupSplashDelayStatus.Size = 17
        startupSplashDelayStatus.Color = AUTO_MOVE_DELAY_ENABLED
            and Color3.fromRGB(40, 255, 95)
            or Color3.fromRGB(255, 70, 70)
        startupSplashDelayStatus.Outline = true
        startupSplashDelayStatus.Center = false
        startupSplashDelayStatus.Visible = true
        startupSplashSubtitle.Text = "F3 TO TURN ON/OFF"
        startupSplashSubtitle.Position = Vector2.new(x, 168)
        startupSplashSubtitle.Size = 19
        startupSplashSubtitle.Color = Color3.fromRGB(235, 235, 235)
        startupSplashSubtitle.Outline = true
        startupSplashSubtitle.Center = false
        startupSplashSubtitle.Visible = true
        startupSplashMenuHint.Text = "F4 = DELAY ON/OFF"
        startupSplashMenuHint.Position = Vector2.new(x, 193)
        startupSplashMenuHint.Size = 19
        startupSplashMenuHint.Color = Color3.fromRGB(235, 235, 235)
        startupSplashMenuHint.Outline = true
        startupSplashMenuHint.Center = false
        startupSplashMenuHint.Visible = true
        startupSplashShiftHint = Drawing.new("Text")
        startupSplashShiftHint.Text = "RIGHT SHIFT = MENU"
        startupSplashShiftHint.Position = Vector2.new(x, 218)
        startupSplashShiftHint.Size = 19
        startupSplashShiftHint.Color = Color3.fromRGB(235, 235, 235)
        startupSplashShiftHint.Outline = true
        startupSplashShiftHint.Center = false
        startupSplashShiftHint.Visible = true
        task.delay(6, function()
            if startupSplash then
                pcall(function() startupSplash:Remove() end)
                startupSplash = nil
            end
            if startupSplashSubtitle then
                pcall(function() startupSplashSubtitle:Remove() end)
                startupSplashSubtitle = nil
            end
            if startupSplashDelayStatus then
                pcall(function() startupSplashDelayStatus:Remove() end)
                startupSplashDelayStatus = nil
            end
            if startupSplashMenuHint then
                pcall(function() startupSplashMenuHint:Remove() end)
                startupSplashMenuHint = nil
            end
            if startupSplashShiftHint then
                pcall(function() startupSplashShiftHint:Remove() end)
                startupSplashShiftHint = nil
            end
            if startupSplashMateStatus then
                pcall(function() startupSplashMateStatus:Remove() end)
                startupSplashMateStatus = nil
            end
        end)
    end)
end

local function autoMoveWait(minimum, maximum)
    if not AUTO_MOVE_DELAY_ENABLED then return 0 end
    local delay = minimum + math.random() * math.max(0, maximum - minimum)
    task.wait(delay)
    return delay
end

local function gameOverDetected()
    local detected = false
    pcall(function()
        local gui = player and player:FindFirstChildOfClass("PlayerGui")
        local chess = gui and gui:FindFirstChild("ChessUI")
        local modals = chess and chess:FindFirstChild("Modals")
        local modal = modals and (modals:FindFirstChild("GameOver") or modals:FindFirstChild("GameResult"))
        if not modal then return end
        local text = ""
        for _, object in ipairs(modal:GetDescendants()) do
            if object.ClassName == "TextLabel" or object.ClassName == "TextButton" then
                local value = tostring(object.Text or "")
                if value ~= "" then text = text .. " " .. string.lower(value) end
            end
        end
        detected = string.find(text, "draw", 1, true) ~= nil
            or string.find(text, "repetition", 1, true) ~= nil
            or string.find(text, "stalemate", 1, true) ~= nil
            or string.find(text, "checkmate", 1, true) ~= nil
            or string.find(text, "wins", 1, true) ~= nil
            or string.find(text, "won", 1, true) ~= nil
            or string.find(text, "resign", 1, true) ~= nil
            or string.find(text, "timeout", 1, true) ~= nil
            or string.find(text, "time out", 1, true) ~= nil
    end)
    return detected
end

local function clickQueueText(text)
    local ok, clicked = pcall(function()
        local gui = player and player:FindFirstChildOfClass("PlayerGui")
        local chess = gui and gui:FindFirstChild("ChessUI")
        local root = chess and chess:FindFirstChild("Root")
        local side = root and root:FindFirstChild("Side")
        local panel = side and side:FindFirstChild("Panel")
        local body = panel and panel:FindFirstChild("Body")
        local home = body and body:FindFirstChild("Home")
        local list = home and home:FindFirstChild("ScrollingFrame")
        if not list then return false end
        for _, button in ipairs(list:GetDescendants()) do
            if button.ClassName == "TextButton" then
                for _, label in ipairs(button:GetDescendants()) do
                    if label.ClassName == "TextLabel" and tostring(label.Text) == text then
                        local pos = label.AbsolutePosition
                        mousemoveabs(math.floor(pos.X + 12), math.floor(pos.Y + 10))
                        task.wait(0.08)
                        mouse1click()
                        task.wait(0.12)
                        return true
                    end
                end
            end
        end
        return false
    end)
    return ok and clicked == true
end

local function ensurePlayTab()
    local ok, clicked = pcall(function()
        local gui = player and player:FindFirstChildOfClass("PlayerGui")
        local chess = gui and gui:FindFirstChild("ChessUI")
        local root = chess and chess:FindFirstChild("Root")
        local nav = root and root:FindFirstChild("Nav")
        local dock = nav and nav:FindFirstChild("Dock")
        local play = dock and dock:FindFirstChild("play")
        if not play then return false end
        local pos = play.AbsolutePosition
        mousemoveabs(math.floor(pos.X + 25), math.floor(pos.Y + 15))
        task.wait(0.08)
        mouse1click()
        task.wait(0.18)
        return true
    end)
    return ok and clicked == true
end

local function clickNewGameButton()
    local ok, clicked = pcall(function()
        local gui = player and player:FindFirstChildOfClass("PlayerGui")
        local chess = gui and gui:FindFirstChild("ChessUI")
        local root = chess and chess:FindFirstChild("Root")
        local side = root and root:FindFirstChild("Side")
        local panel = side and side:FindFirstChild("Panel")
        local body = panel and panel:FindFirstChild("Body")
        local gamePanel = body and body:FindFirstChild("Game")
        local actions = gamePanel and gamePanel:FindFirstChild("Actions")
        if not actions then return false end
        local target
        for _, label in ipairs(actions:GetDescendants()) do
            if label.ClassName == "TextLabel" and tostring(label.Text) == "New Game" then
                target = label
                break
            end
        end
        if not target then return false end
        local pos = target.AbsolutePosition
        -- Matcha reports zero-sized text labels for this UI.  Use a lower
        -- point inside the button and the same hit-test nudge as chess moves.
        local x, y = math.floor(pos.X + 18), math.floor(pos.Y + 25)
        mousemoveabs(x + 2, y + 1)
        task.wait(0.01)
        mousemoveabs(x - 2, y - 1)
        task.wait(0.01)
        mousemoveabs(x, y)
        task.wait(0.10)
        mouse1click()
        task.wait(0.25)
        return true
    end)
    return ok and clicked == true
end

local function autoQueueStep(gameOver)
    if not queueState.enabled then
        queueState.submitted = false
        return
    end
    if not gameOver then
        if queueState.submitted and tick() - queueState.lastAttempt > 5 then queueState.submitted = false end
        return
    end
    if queueState.submitted or tick() - queueState.lastAttempt < 2 then return end
    queueState.lastAttempt = tick()
    if clickNewGameButton() then
        queueState.submitted = true
        print("[Chess Queue] New Game requested")
        return
    end
    if not ensurePlayTab() then return end
    clickQueueText(queueState.mode)
    clickQueueText(queueState.time)
    if clickQueueText("Find a Match") then
        queueState.submitted = true
        print("[Chess Queue] Searching: " .. queueState.mode .. " " .. queueState.time)
    end
end
local applyPlayAs
local newGameRequested = false
local promotionNames = {q="Queen", r="Rook", b="Bishop", n="Knight"}
local lastStatusCheck = 0
local lastAnnouncement = nil
local castlingRights = "KQkq"
local enPassantTarget = "-"
local pieceTypes = {}
local CUSTOM_UI_CHOICE_FILE = "rochess_ui_choice.json"
local useCustomUI = false
local customUI = nil
local CALIBRATION_FILE = "rochess_calibration.json"
local POSITION_CACHE_FILE = "rochess_position_cache.json"
local lastCachedFen = nil
local calibrationSignature = nil
local calibrationSaved = false
local calibrationOffsetX = 0
local calibrationOffsetY = 0
local calibrationSquareScale = 1
-- Calibration is an explicit UI action.  It must not block the normal
-- detector on startup; saved offsets are still used when present.
local calibrationActive = false
local calibrationConfirm = false
local calibrationPoints = {}
local calibrationDrawings = {}
local whiteToMove = true
pcall(function()
    if isfile(CALIBRATION_FILE) then
        local saved = HttpService:JSONDecode(readfile(CALIBRATION_FILE))
        calibrationOffsetX = tonumber(saved.offsetX) or 0
        calibrationOffsetY = tonumber(saved.offsetY) or 0
        -- Older calibration files should not force calibration mode on every
        -- execution.  Use their offsets, but only enter calibration after the
        -- user presses Start visual calibration.
        calibrationActive = false
        calibrationSquareScale = tonumber(saved.squareScale) or 1
    end
end)

local function removeArrow()
    for _, arrow in ipairs(arrows) do
        if arrow.Line then arrow.Line:Remove() end
        if arrow.Head then arrow.Head:Remove() end
        if arrow.Label then arrow.Label:Remove() end
        if arrow.OutlineFrom then arrow.OutlineFrom:Remove() end
        if arrow.OutlineTo then arrow.OutlineTo:Remove() end
    end
    arrows = {}
end

local function showPrimaryTileOutlines(fromSquare, toSquare)
    if not Drawing then return end
    local function centerAndSize(name)
        local center = boardCenters[name]
        if not center or not cachedSpacing or cachedSpacing < 4 then return nil end
        local scale = calibrationSquareScale or 1
        local size = Vector2.new(cachedSpacing * scale, cachedSpacing * scale)
        return Vector2.new(center.X + calibrationOffsetX, center.Y + calibrationOffsetY), size
    end
    local entries = {}
    for _, name in ipairs({fromSquare, toSquare}) do
        local center, size = centerAndSize(name)
        if center and size then
            local outline = Drawing.new("Square")
            local border = 4
            outline.Position = Vector2.new(center.X - size.X / 2 + border / 2, center.Y - size.Y / 2 + border / 2)
            outline.Size = Vector2.new(size.X - border, size.Y - border)
            outline.Color = Color3.fromRGB(80, 255, 105)
            outline.Thickness = border
            outline.Filled = false
            pcall(function() outline.ZIndex = 1200 end)
            outline.Visible = true
            entries[#entries + 1] = outline
        end
    end
    if #entries > 0 then
        local item = arrows[#arrows]
        if item then
            item.OutlineFrom, item.OutlineTo = entries[1], entries[2]
        else
            for _, outline in ipairs(entries) do outline:Remove() end
        end
    end
end

local function showArrow(fromSquare, toSquare, color, labelText)
    local function liveCenter(name)
        local square = boardSquareObjects[name]
        if square then
            local ok, position, size = pcall(function()
                return square.AbsolutePosition, square.AbsoluteSize
            end)
            if ok and position and size and size.X >= 2 and size.Y >= 2 then
                return Vector2.new(position.X + size.X / 2, position.Y + size.Y / 2)
            end
        end
        return boardCenters[name]
    end
    local function adjusted(point)
        if not point then return nil end
        return Vector2.new(point.X + calibrationOffsetX, point.Y + calibrationOffsetY)
    end
    local fromPoint, toPoint = adjusted(liveCenter(fromSquare)), adjusted(liveCenter(toSquare))
    if not fromPoint or not toPoint or not Drawing then return end
    local dx, dy = toPoint.X - fromPoint.X, toPoint.Y - fromPoint.Y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return end
    local ux, uy = dx / length, dy / length
    local px, py = -uy, ux
    local tip = toPoint
    local left = Vector2.new(toPoint.X - ux * 18 + px * 9, toPoint.Y - uy * 18 + py * 9)
    local right = Vector2.new(toPoint.X - ux * 18 - px * 9, toPoint.Y - uy * 18 - py * 9)
    local arrowLine = Drawing.new("Line")
    arrowLine.From = fromPoint
    arrowLine.To = Vector2.new(toPoint.X - ux * 8, toPoint.Y - uy * 8)
    arrowLine.Color = color
    arrowLine.Thickness = 4
    pcall(function() arrowLine.ZIndex = 900 end)
    arrowLine.Visible = true
    local arrowHead = Drawing.new("Triangle")
    arrowHead.PointA, arrowHead.PointB, arrowHead.PointC = tip, left, right
    arrowHead.Color = color
    arrowHead.Filled = true
    pcall(function() arrowHead.ZIndex = 901 end)
    arrowHead.Visible = true
    local label
    if labelText and labelText ~= "" then
        label = Drawing.new("Text")
        label.Text = tostring(labelText):gsub("PROMOTE TO ", "PROMOTE: ")
        label.Position = Vector2.new(toPoint.X, toPoint.Y - 28)
        label.Size = 14
        label.Center = true
        label.Outline = true
        label.Color = Color3.fromRGB(255, 245, 80)
        pcall(function() label.Font = 2 end)
        pcall(function() label.ZIndex = 100 end)
        label.Visible = true
    end
    arrows[#arrows + 1] = {Line = arrowLine, Head = arrowHead, Label = label}
end

local function saveCalibration(signature)
    if calibrationSaved and calibrationSignature == signature then return end
    calibrationSignature = signature
    calibrationSaved = true
    pcall(function()
        writefile(CALIBRATION_FILE, HttpService:JSONEncode({
            signature=signature,
            version=4,
            offsetX=calibrationOffsetX,
            offsetY=calibrationOffsetY,
            squareScale=calibrationSquareScale,
        }))
    end)
    pcall(function()
    end)
end

local function clearCalibrationDrawings()
    for _, drawing in ipairs(calibrationDrawings) do pcall(function() drawing:Remove() end) end
    calibrationDrawings = {}
end

local function beginVisualCalibration()
    calibrationActive = true
    calibrationConfirm = false
    calibrationPoints = {}
    clearCalibrationDrawings()
    removeArrow()
    print("[Chess Detect] Drag the four calibration endpoints, then press Save visual calibration")
end

local function updateVisualCalibration()
    if not calibrationActive then return end
    local function center(square)
        local p = boardCenters[square]
        return p and Vector2.new(p.X + calibrationOffsetX, p.Y + calibrationOffsetY)
    end
    local definitions = {
        {from="e2", to="e4", color=Color3.fromRGB(40,220,80)},
        {from="g1", to="f3", color=Color3.fromRGB(70,140,255)},
    }
    for i, d in ipairs(definitions) do
        calibrationPoints[i] = calibrationPoints[i] or {from=center(d.from), to=center(d.to), held=nil}
        local point = calibrationPoints[i]
        local mouse = player:GetMouse()
        local mx, my = tonumber(mouse and mouse.X), tonumber(mouse and mouse.Y)
        if mx and my and ismouse1pressed() then
            if not point.held then
                local function near(p) return p and math.abs(p.X-mx) < 28 and math.abs(p.Y-my) < 28 end
                if near(point.from) then point.held = "from" elseif near(point.to) then point.held = "to" end
            end
            if point.held == "from" then point.from = Vector2.new(mx,my) end
            if point.held == "to" then point.to = Vector2.new(mx,my) end
        else
            point.held = nil
        end
        local line = calibrationDrawings[(i-1)*3+1]
        local head = calibrationDrawings[(i-1)*3+2]
        local text = calibrationDrawings[(i-1)*3+3]
        if not line then
            line, head, text = Drawing.new("Line"), Drawing.new("Triangle"), Drawing.new("Text")
            calibrationDrawings[(i-1)*3+1], calibrationDrawings[(i-1)*3+2], calibrationDrawings[(i-1)*3+3] = line, head, text
        end
        local dx, dy = point.to.X-point.from.X, point.to.Y-point.from.Y
        local length = math.max(1, math.sqrt(dx*dx+dy*dy)); local ux, uy = dx/length, dy/length; local px, py = -uy, ux
        line.From, line.To, line.Color, line.Thickness, line.Visible = point.from, Vector2.new(point.to.X-ux*8,point.to.Y-uy*8), d.color, 4, true
        head.PointA, head.PointB, head.PointC, head.Color, head.Filled, head.Visible = point.to, Vector2.new(point.to.X-ux*18+px*9,point.to.Y-uy*18+py*9), Vector2.new(point.to.X-ux*18-px*9,point.to.Y-uy*18-py*9), d.color, true, true
        text.Text, text.Position, text.Size, text.Center, text.Outline, text.Visible = i == 1 and "DRAG TO E2-E4" or "DRAG TO G1-F3", Vector2.new(point.to.X,point.to.Y+22), 16, true, true, true
    end
    if calibrationConfirm then
        local dx, dy, count = 0, 0, 0
        for i, d in ipairs(definitions) do
            local baseFrom, baseTo = boardCenters[d.from], boardCenters[d.to]
            local point = calibrationPoints[i]
            if baseFrom and baseTo and point then
                dx = dx + ((point.from.X-baseFrom.X)+(point.to.X-baseTo.X))/2
                dy = dy + ((point.from.Y-baseFrom.Y)+(point.to.Y-baseTo.Y))/2
                count = count + 1
            end
        end
        if count > 0 then calibrationOffsetX, calibrationOffsetY = dx/count, dy/count end
        calibrationSaved, calibrationSignature, calibrationConfirm = false, nil, false
        saveCalibration("manual")
        calibrationActive = false
        clearCalibrationDrawings()
        print(string.format("[Chess Detect] Visual calibration saved: X=%.1f Y=%.1f", calibrationOffsetX, calibrationOffsetY))
    end
end

local RoChessUI
local function setupInterfaceChoice()
    local savedChoice
    pcall(function()
        if isfile(CUSTOM_UI_CHOICE_FILE) then
            local saved = HttpService:JSONDecode(readfile(CUSTOM_UI_CHOICE_FILE))
            savedChoice = saved and saved.choice
        end
    end)
    if savedChoice == "matcha" then
        useCustomUI = false
        return false
    end
    local ok, jdui = pcall(function()
        local source = httpget("https://raw.githubusercontent.com/jdev-studio/jdui/refs/heads/main/JDUI")
        -- Keep long tab titles instead of JDUI truncating them with "..".
        source = source:gsub('return Q%(g, 1, s%) %.%. "%.%.";', 'return g;')
        source = source:gsub('return n<4 and s:sub%(1,n%) or s:sub%(1,n%-3%)%.%."%.%.%."', 'return s')
        -- Matcha can stall when JDUI pre-scans every keyboard code on textbox focus.
        -- Text capture still receives newly pressed keys without this pre-scan.
        source = source:gsub('for k=8,254 do capture%.keys%[k%]=iskeypressed%(k%) end', '')
        source = source:gsub('for k=8,254 do cap%.keys%[k%]=iskeypressed%(k%) end', '')
        -- JDUI's stock sidebar always renders a player avatar. Remove only that
        -- profile block and frame rules; the rest of the library remains unchanged.
        source = source:gsub("if not avatar%(%s*26%.5%s*,%s*26%.5%s*,%s*32%s*%) then.-end", "if false then end")
        source = source:gsub('box%("brandBadge".-\n', "")
        source = source:gsub('box%("sidebarRule".-\n', "")
        source = source:gsub('box%("sidebar".-\n', "")
        source = source:gsub('box%("rim".-\n', "")
        source = source:gsub('label%("playerInitial".-\n', "")
        source = source:gsub('label%("playerName".-\n', "")
        source = source:gsub('label%("playerUsername".-\n', "")
        -- Keep the single RoChess page but remove JDUI's navigation rail.
        source = source:gsub('   box%("sidebar".-label%("keyhint".-\n', "")
        source = source:gsub('contentLeft=99', 'contentLeft=20')
        source = source:gsub('contentLeft=20%+108%*sidebarOpen', 'contentLeft=20')
        -- Skip JDUI's animated loading/title sequence.
        source = source:gsub('local introStart,introDone,introChimed,introSound=nil,false,false,nil', 'local introStart,introDone,introChimed,introSound=nil,true,true,nil')
        -- Prevent the hidden sidebar from expanding when the mouse crosses it.
        source = source:gsub('local expand=sidebarOver or %(sidebarOpen>%.01 and now%-sidebarLeaveTime<%.12%)', 'local expand=false')
        source = source:gsub('smallButton%("close".-requestClose%)', "")
        source = source:gsub('for i=1,math%.min%(%s*5,%s*#app%.Tabs%-tabOffset%) do.-   if #app%.Tabs>5 then', 'if #app.Tabs>5 then')
        source = source:gsub('   box%(tab%.Id%.%."nav".-\n', "")
        source = source:gsub('   box%(tab%.Id%.%."rail".-\n', "")
        source = source:gsub('   icon%(tab%.Id%.%."icon".-\n', "")
        source = source:gsub('   label%(tab%.Id%.%."name".-\n', "")
        source = source:gsub('   if over and click then click=false;tab:Select%(%) end\n', "")
        local loaded = loadstring(source)() or _G.JDUI
        pcall(function() loaded.Effects = false end)
        return loaded
    end)
    if not ok or type(jdui) ~= "table" then
        print("[RoChess UI] JDUI failed to load; using Matcha UI")
        return false
    end
    useCustomUI = true
    local main = jdui:AddTab({Title="RoChess | F3 Auto Move | RShift Menu", Icon="bolt"})
    local engine = main:AddIsland({Title="Engine", Description="Choose the analysis backend"})
    engine:AddDropdown({Title="Engine", Options={"Stockfish","Maia (Human Like)"}, Default=ENGINE=="maia" and "Maia (Human Like)" or "Stockfish", Callback=function(value)
        ENGINE = value == "Maia (Human Like)" and "maia" or "stockfish"
    end})
    engine:AddDropdown({Title="Strength", Options={"Low","Medium","High"}, Default=STRENGTH:gsub("^%l",string.upper), Callback=function(value) STRENGTH=string.lower(value) end})
    local targetEloText = TARGET_ELO and tostring(TARGET_ELO) or ""
    engine:AddTextbox({Title="Target Elo", Placeholder="800-3000 or blank", Default=TARGET_ELO and tostring(TARGET_ELO) or "", Callback=function(first, second)
        targetEloText = tostring(second or first or "")
    end})
    engine:AddButton({Title="Apply Target Elo", ButtonText="Apply", Callback=function()
        local text = tostring(targetEloText or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local number = tonumber(text)
        if text == "" then
            TARGET_ELO = nil
            print("[Chess] Target Elo cleared; using preset strength")
        elseif number and number >= 800 and number <= 3000 then
            TARGET_ELO = math.max(800, math.min(3000, math.floor(number + 0.5)))
            print("[Chess] Target Elo applied: " .. tostring(TARGET_ELO) .. " (next analysis)")
        else
            print("[Chess] Invalid Target Elo; enter 800-3000 or leave it blank")
        end
    end})
    local gameTab = main
    local game = gameTab:AddIsland({Title="Game settings", Description="Position and move preferences"})
    game:AddDropdown({Title="Play as", Options={"White","Black"}, Default=PLAY_AS, Callback=function(value)
        if not playAsUiReady then return end
        colorManualOverride = true
        AUTO_DETECT_COLOR = false
        applyPlayAs(value)
    end})
    game:AddDropdown({Title="Playing style", Options={"Standard","Aggressive","Defensive"}, Default=PLAY_STYLE:gsub("^%l",string.upper), Callback=function(value) PLAY_STYLE=string.lower(value) end})
    game:AddDropdown({Title="Opening", Options={"Automatic","Italian Game","Sicilian Defense","French Defense","Caro-Kann Defense","Alien Gambit","Queen's Gambit","King's Indian Defense","English Opening"}, Default=OPENING_NAME, Callback=function(value)
        OPENING_NAME=value; openingActive=value~="Automatic"; moveHistory={}; openingRefreshRequested=true; newGameRequested=true; removeArrow()
    end})
    game:AddToggle({Title="Second best move", Default=SECOND_MOVE_ENABLED, Callback=function(value) SECOND_MOVE_ENABLED=value end})
    game:AddToggle({Title="Max Stockfish (slower)", Default=false, Callback=function(value)
        MAX_STOCKFISH = value
    end})
    game:AddToggle({Title="Premove", Default=SHOW_OUT_OF_TURN, Callback=function(value)
        SHOW_OUT_OF_TURN = value
        analysisRefreshRequested = true
    end})
    game:AddToggle({Title="Auto-start auto-move", Default=AUTO_START_AUTO_MOVE, Callback=function(value)
        AUTO_START_AUTO_MOVE = value == true
        AUTO_MOVE = AUTO_START_AUTO_MOVE
        analysisRefreshRequested = true
        pcall(function()
            writefile(AUTO_START_FILE, HttpService:JSONEncode({auto_start=AUTO_START_AUTO_MOVE}))
        end)
    end})
    game:AddToggle({Title="Auto Queue after game", Default=queueState.enabled, Callback=function(value)
        queueState.enabled = value == true
        queueState.submitted = false
    end})
    game:AddDropdown({Title="Queue mode", Options={"Bullet","Blitz","Rapid"}, Default=queueState.mode, Callback=function(value)
        queueState.mode = value
        queueState.submitted = false
    end})
    game:AddDropdown({Title="Queue time", Options={"3 min","3|2","5 min"}, Default=queueState.time, Callback=function(value)
        queueState.time = value
        queueState.submitted = false
    end})
    game:AddSlider({Title="Auto-move minimum delay", Min=0.01, Max=1.00, Step=0.01, Default=AUTO_MOVE_MIN_DELAY, Callback=function(value)
        AUTO_MOVE_MIN_DELAY = math.max(0.01, math.min(AUTO_MOVE_MAX_DELAY, tonumber(value) or AUTO_MOVE_MIN_DELAY))
    end})
    game:AddSlider({Title="Auto-move maximum delay", Min=0.01, Max=2.00, Step=0.01, Default=AUTO_MOVE_MAX_DELAY, Callback=function(value)
        AUTO_MOVE_MAX_DELAY = math.max(AUTO_MOVE_MIN_DELAY, math.min(2.00, tonumber(value) or AUTO_MOVE_MAX_DELAY))
    end})
    local actions = gameTab:AddIsland({Title="Actions", Description="Game and position controls"})
    actions:AddButton({Title="New Game", ButtonText="Reset", Callback=function()
        pcall(function() if isfile(POSITION_CACHE_FILE) then delfile(POSITION_CACHE_FILE) end end)
        lastCachedFen = nil
        if not colorManualOverride then
            AUTO_DETECT_COLOR = true
            colorCandidate, colorCandidateCount = nil, 0
            cachedRank1, cachedFile1 = nil, nil
        end
        newGameRequested = true
        print("[Chess] New Game requested")
    end})
    actions:AddButton({Title="Visual Calibration", ButtonText="Open", Callback=function()
        beginVisualCalibration()
        print("[Chess] Visual calibration opened")
    end})
    actions:AddButton({Title="Save visual calibration", ButtonText="Save", Callback=function()
        if calibrationActive then
            calibrationConfirm = true
            print("[Chess] Calibration save requested")
        else
            print("[Chess] Calibration is not active")
        end
    end})
    actions:AddButton({Title="Reset calibration", ButtonText="Reset", Callback=function()
        pcall(function() if isfile(CALIBRATION_FILE) then delfile(CALIBRATION_FILE) end end)
        calibrationOffsetX, calibrationOffsetY, calibrationSquareScale = 0, 0, 1
        calibrationSaved, calibrationSignature = false, nil
        boardCenters = {}
        cachedSquares = nil
        calibrationActive = false
        print("[Chess Detect] Calibration reset to default")
    end})
    actions:AddButton({Title="Use Matcha UI next launch", ButtonText="Switch", Callback=function()
        pcall(function() writefile(CUSTOM_UI_CHOICE_FILE, HttpService:JSONEncode({choice="matcha"})) end)
        pcall(function() jdui:Notify({Title="Saved", Content="Matcha UI will open next launch.", Type="success", Duration=4}) end)
    end})
    jdui.Tabs = {main}
    pcall(function() jdui:SetConfig("rochess") end)
    pcall(function() jdui:SetKeybind(0xA1) end)
    pcall(function() jdui:SetTheme("Black") end)
    pcall(function() jdui:SetLayout("Compact") end)
    pcall(function() jdui:SetLayout({Height=28, Gap=4, Padding=6, IslandPadding=7, IslandBorder=0, IslandOpacity=0.58, IslandCorner=6, RowHeight=22, RowGap=2, BoxHeight=24, ButtonHeight=24}) end)
    pcall(function() jdui:SetOverflow("Scroll") end)
    pcall(function() jdui:SetOpacity(1) end)
    pcall(function() jdui:SetTitle("RoChess") end)
    pcall(function() jdui:SetSubtitle("") end)
    pcall(function() jdui:SetEffects(false) end)
    -- Start hidden; Right Shift remains the menu toggle key.
    pcall(function() jdui:SetOpen(false) end)
    main:Select()
    return true
end

RoChessUI = {}
do
    local WHITE = Color3.fromRGB(235,240,248)
    local MUTED = Color3.fromRGB(155,166,184)
    local PANEL = Color3.fromRGB(25,30,40)
    local CARD = Color3.fromRGB(35,42,55)
    local function add(list, kind, props)
        local object = Drawing.new(kind)
        for key, value in pairs(props) do pcall(function() object[key] = value end) end
        list[#list+1] = object
        return object
    end
    local function inside(mouse,x,y,w,h)
        return mouse and mouse.X >= x and mouse.X <= x+w and mouse.Y >= y and mouse.Y <= y+h
    end
    function RoChessUI.new(callbacks)
        local ui = {callbacks=callbacks or {}, objects={}, controls={}, popup=true, visible=true, pressed=false, selected=nil, dragging=false, dragX=0, dragY=0, rightShift=false, x=32, y=80, w=330}
        local function text(value,x,y,size,color)
            return add(ui.objects,"Text",{Text=value,Position=Vector2.new(x,y),Size=size or 14,Color=color or WHITE,Outline=true,Visible=true,ZIndex=200})
        end
        local function button(id,label,x,y,w,h)
            local box=add(ui.objects,"Square",{Position=Vector2.new(x,y),Size=Vector2.new(w,h),Color=CARD,Filled=true,Rounding=8,Visible=true,ZIndex=199})
            text(label,x+14,y+8,13,WHITE)
            ui.controls[#ui.controls+1]={id=id,x=x,y=y,w=w,h=h}
        end
        local function popup()
            add(ui.objects,"Square",{Position=Vector2.new(0,0),Size=Vector2.new(1920,1080),Color=Color3.fromRGB(8,11,17),Transparency=.35,Filled=true,Visible=true,ZIndex=190})
            add(ui.objects,"Square",{Position=Vector2.new(530,315),Size=Vector2.new(420,250),Color=PANEL,Filled=true,Visible=true,ZIndex=191})
            text("RoChess interface",570,350,22,WHITE); text("Choose which interface to use",570,385,14,MUTED)
            button("custom","Use RoChess UI",570,430,160,48); button("matcha","Use Matcha UI",750,430,160,48)
        end
        local function panel()
            ui.w=620
            add(ui.objects,"Square",{Position=Vector2.new(ui.x,ui.y),Size=Vector2.new(ui.w,520),Color=PANEL,Filled=true,Rounding=14,Visible=true,ZIndex=190})
            add(ui.objects,"Square",{Position=Vector2.new(ui.x,ui.y),Size=Vector2.new(64,520),Color=Color3.fromRGB(18,22,31),Filled=true,Rounding=14,Visible=true,ZIndex=191})
            text("R",ui.x+23,ui.y+24,22,WHITE)
            text("A",ui.x+24,ui.y+88,19,Color3.fromRGB(150,120,255))
            text("S",ui.x+24,ui.y+150,19,MUTED)
            text("M",ui.x+23,ui.y+212,19,MUTED)
            text("RoChess",ui.x+92,ui.y+24,24,WHITE)
            text("Chess assistant",ui.x+92,ui.y+56,13,MUTED)
            text("RIGHTSHIFT  •  HIDE / SHOW",ui.x+430,ui.y+31,10,MUTED)
            local function heading(value,x,y)
                text(value,x,y,11,Color3.fromRGB(170,155,255))
            end
            local function row(id,label,value,x,y,w)
                text(label,x,y,12,MUTED)
                button(id,value,x,y+17,w,32)
            end
            heading("ENGINE",ui.x+92,ui.y+100)
            heading("GAME SETTINGS",ui.x+330,ui.y+100)
            add(ui.objects,"Square",{Position=Vector2.new(ui.x+84,ui.y+120),Size=Vector2.new(220,210),Color=Color3.fromRGB(31,37,49),Filled=true,Rounding=10,Visible=true,ZIndex=192})
            add(ui.objects,"Square",{Position=Vector2.new(ui.x+320,ui.y+120),Size=Vector2.new(276,210),Color=Color3.fromRGB(31,37,49),Filled=true,Rounding=10,Visible=true,ZIndex=192})
            row("engine","Engine",ENGINE=="maia" and "Maia (Human)" or "Stockfish",ui.x+104,ui.y+143,180)
            row("strength","Strength",STRENGTH,ui.x+104,ui.y+198,180)
            row("elo","Target Elo",tostring(TARGET_ELO or "Off"),ui.x+104,ui.y+253,180)
            row("side","Play as",PLAY_AS,ui.x+340,ui.y+143,230)
            row("style","Style",PLAY_STYLE,ui.x+340,ui.y+198,230)
            row("opening","Opening",OPENING_NAME,ui.x+340,ui.y+253,230)
            heading("ACTIONS",ui.x+92,ui.y+360)
            add(ui.objects,"Square",{Position=Vector2.new(ui.x+84,ui.y+380),Size=Vector2.new(512,90),Color=Color3.fromRGB(31,37,49),Filled=true,Rounding=10,Visible=true,ZIndex=192})
            button("newgame","New Game",ui.x+104,ui.y+405,145,34)
            button("calibrate","Calibrate",ui.x+264,ui.y+405,145,34)
            button("hide","Minimize",ui.x+424,ui.y+405,145,34)
        end
        local function rebuild()
            for _, object in ipairs(ui.objects) do pcall(function() object:Remove() end) end
            ui.objects, ui.controls = {}, {}
            panel()
        end
        function ui:choose(kind)
            self.popup=false; self.selected=kind
            for _, object in ipairs(self.objects) do pcall(function() object:Remove() end) end
            self.objects={}; self.controls={}
            if kind=="custom" then panel(); if self.callbacks.onCustom then self.callbacks.onCustom() end
            elseif self.callbacks.onMatcha then self.visible=false; self.callbacks.onMatcha() end
        end
        function ui:step()
            if not self.visible then return end
            local mouse=player and player:GetMouse(); local down=ismouse1pressed()
            local shift = false
            pcall(function() shift = game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.RightShift) end)
            if shift and not self.rightShift then self.visible = not self.visible end
            self.rightShift = shift
            if not self.visible then return end
            if self.selected == "custom" and mouse then
                if down and not self.dragging and inside(mouse,self.x,self.y,self.w,70) then
                    self.dragging, self.dragX, self.dragY = true, mouse.X, mouse.Y
                elseif not down then
                    self.dragging = false
                end
                if self.dragging then
                    local dx,dy=mouse.X-self.dragX,mouse.Y-self.dragY
                    self.x,self.y=self.x+dx,self.y+dy; self.dragX,self.dragY=mouse.X,mouse.Y
                    for _, object in ipairs(self.objects) do pcall(function() object.Position=Vector2.new(object.Position.X+dx,object.Position.Y+dy) end) end
                    for _, control in ipairs(self.controls) do control.x,control.y=control.x+dx,control.y+dy end
                    return
                end
            end
            if down and not self.pressed then
                for _, control in ipairs(self.controls) do
                    if inside(mouse,control.x,control.y,control.w,control.h) then
                        if control.id=="custom" or control.id=="matcha" then self:choose(control.id)
                        elseif control.id=="hide" then self.visible=false
                        elseif self.callbacks[control.id] then self.callbacks[control.id](); rebuild() end
                        break
                    end
                end
            end
            self.pressed=down
        end
        popup()
        return ui
    end
end

setupInterfaceChoice()
playAsUiReady = true

if not useCustomUI and UI and UI.AddTab then
    UI.AddTab("RoChess AI", function(tab)
        local settings = tab:Section("Game Settings", "Left")
        settings:Combo("chess_play_as", "Play as", {"White", "Black"}, 0, function(_, text)
            -- The polling logic below handles changes. Do not treat the
            -- initial callback as a manual override.
        end)
        settings:Combo("chess_strength", "Strength", {"Low", "Medium", "High"}, 2, function(_, text)
            STRENGTH = string.lower(text)
        end)
        settings:Combo("chess_style", "Playing style", {"Standard", "Aggressive", "Defensive"}, 0, function(_, text)
            PLAY_STYLE = string.lower(text)
        end)
        settings:Combo("chess_engine", "Engine", {"Stockfish", "Maia (Human Like)"}, 0, function(_, text)
            ENGINE = text == "Maia (Human Like)" and "maia" or "stockfish"
        end)
        settings:Combo("chess_second_move", "Second best move", {"Off", "On"}, 1, function(_, text)
            SECOND_MOVE_ENABLED = text == "On"
        end)
        settings:Combo("chess_max_stockfish", "Max Stockfish (depth 16)", {"Off", "On"}, 0, function(_, text)
            MAX_STOCKFISH = text == "On"
        end)
        settings:Combo("chess_premove", "Premove", {"Off", "On"}, 0, function(_, text)
            SHOW_OUT_OF_TURN = text == "On"
            analysisRefreshRequested = true
        end)
        settings:Combo("chess_auto_queue", "Auto Queue after game", {"Off", "On"}, 0, function(_, text)
            queueState.enabled = text == "On"
            queueState.submitted = false
        end)
        settings:Combo("chess_queue_mode", "Queue mode", {"Bullet", "Blitz", "Rapid"}, 1, function(_, text)
            queueState.mode = text
            queueState.submitted = false
        end)
        settings:Combo("chess_queue_time", "Queue time", {"3 min", "3|2", "5 min"}, 1, function(_, text)
            queueState.time = text
            queueState.submitted = false
        end)
        settings:Text("Controls: Right Shift closes menu | F3 stops/starts auto-play")
        settings:Combo("chess_opening", "Opening", {"Automatic", "Italian Game", "Sicilian Defense", "French Defense", "Caro-Kann Defense", "Alien Gambit", "Queen's Gambit", "King's Indian Defense", "English Opening"}, 0, function(_, text)
            OPENING_NAME = text
            openingActive = OPENING_NAME ~= "Automatic"
            moveHistory = {}
            openingRefreshRequested = true
            newGameRequested = true
            removeArrow()
            print("[Chess] Opening selected: " .. OPENING_NAME)
        end)
        local eloInput = settings:InputText("chess_target_elo", "Target Elo (800-3000, optional)", "", function() end)
        settings:Button("Apply Target Elo", function()
            local text = ""
            local widgetOk, widgetText = pcall(function() return eloInput:GetValue() end)
            if widgetOk and widgetText then text = widgetText end
            local uiText = UI.GetValue("chess_target_elo")
            if uiText and uiText ~= "" then text = uiText end
            text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local value = tonumber(text)
            if text == "" then
                TARGET_ELO = nil
                print("[Chess] Target Elo cleared; using preset strength")
            elseif value and value >= 800 and value <= 3000 then
                TARGET_ELO = math.max(800, math.min(3000, math.floor(value + 0.5)))
                print("[Chess] Target Elo set to " .. tostring(TARGET_ELO) .. " (applies to the next analysis)")
            else
                print("[Chess] Invalid Target Elo; enter 800-3000 or leave it blank")
            end
        end)
        settings:Text("Target Elo overrides the preset strength.")
        settings:Text("Select your color before playing.")
        settings:Text("Best move: green arrow")
        settings:Button("Start visual calibration", function()
            beginVisualCalibration()
        end)
        settings:Button("Save visual calibration", function()
            calibrationConfirm = true
        end)
        settings:Button("Reset calibration", function()
            pcall(function()
                if isfile(CALIBRATION_FILE) then delfile(CALIBRATION_FILE) end
            end)
            calibrationOffsetX, calibrationOffsetY, calibrationSquareScale = 0, 0, 1
            calibrationSaved, calibrationSignature = false, nil
            boardCenters = {}
            cachedSquares = nil
            calibrationActive = false
            print("[Chess Detect] Calibration reset to default")
        end)
        settings:Button("New Game", function()
            pcall(function() if isfile(POSITION_CACHE_FILE) then delfile(POSITION_CACHE_FILE) end end)
            lastCachedFen = nil
            newGameRequested = true
        end)
        settings:Button("Use RoChess UI next launch", function()
            pcall(function() writefile(CUSTOM_UI_CHOICE_FILE, HttpService:JSONEncode({choice="custom"})) end)
            print("[Chess Detect] RoChess UI saved for next launch")
        end)
    end)
end

local function fenPieces(fen)
    assert(type(fen) == "string" and fen ~= "", "Invalid FEN: empty input")
    local fields = {}
    for field in fen:gmatch("[^%s]+") do fields[#fields + 1] = field end
    assert(#fields >= 2 and #fields <= 6, "Invalid FEN: expected 2 to 6 fields")
    assert(fields[2] == "w" or fields[2] == "b", "Invalid FEN: side to move must be w or b")
    local result, whiteKing, blackKing = {}, 0, 0
    local rank, ranks = 8, 0
    for row in fields[1]:gmatch("[^/]+") do
        ranks = ranks + 1
        assert(rank >= 1, "Invalid FEN: too many ranks")
        local file = 1
        for char in row:gmatch(".") do
            local count = tonumber(char)
            if count then
                assert(count >= 1 and count <= 8, "Invalid FEN: bad empty-square count")
                file = file + count
            else
                local lower = char:lower()
                local names = {p="Pawn", n="Knight", b="Bishop", r="Rook", q="Queen", k="King"}
                assert(names[lower] ~= nil and char:match("^[pnbrqkPNBRQK]$"), "Invalid FEN: unknown piece")
                assert(file <= 8, "Invalid FEN: rank has more than 8 files")
                local color = char == char:upper() and "White" or "Black"
                result[string.char(96 + file) .. tostring(rank)] = color .. " " .. names[lower]
                if lower == "k" then
                    if color == "White" then whiteKing = whiteKing + 1 else blackKing = blackKing + 1 end
                end
                file = file + 1
            end
        end
        assert(file == 9, "Invalid FEN: each rank must contain exactly 8 files")
        rank = rank - 1
    end
    assert(ranks == 8 and rank == 0, "Invalid FEN: expected exactly 8 ranks")
    assert(whiteKing == 1 and blackKing == 1, "Invalid FEN: position must contain one king per side")
    local rights = fields[3] or "-"
    assert(rights == "-" or rights:match("^[KQkq]+$"), "Invalid FEN: bad castling rights")
    local ep = fields[4] or "-"
    assert(ep == "-" or ep:match("^[a-h][36]$"), "Invalid FEN: bad en-passant square")
    local half, full = tonumber(fields[5] or "0"), tonumber(fields[6] or "1")
    assert(half and half >= 0 and half % 1 == 0, "Invalid FEN: bad halfmove clock")
    assert(full and full >= 1 and full % 1 == 0, "Invalid FEN: bad fullmove number")
    return result, fields[2] == "w", rights, ep, half, full
end

local function child(parent, name)
    return parent and parent:FindFirstChild(name) or nil
end

local function squareName(index)
    if FLIP_BOARD then
        index = 65 - index
    end
    return string.char(97 + (index - 1) % 8) .. tostring(math.floor((index - 1) / 8) + 1)
end

local function pieceAtStart(square)
    local file, rank = square:sub(1, 1), tonumber(square:sub(2, 2))
    local back = {a="Rook", b="Knight", c="Bishop", d="Queen", e="King", f="Bishop", g="Knight", h="Rook"}
    if rank == 1 then return "White " .. back[file] end
    if rank == 2 then return "White Pawn" end
    if rank == 7 then return "Black Pawn" end
    if rank == 8 then return "Black " .. back[file] end
end

local function inferMissingPiece(snapshot, types)
    local expected = {}
    local files = {"a", "b", "c", "d", "e", "f", "g", "h"}
    local back = {a="Rook", b="Knight", c="Bishop", d="Queen", e="King", f="Bishop", g="Knight", h="Rook"}
    for _, file in ipairs(files) do
        local kinds = {"White " .. back[file], "White Pawn", "Black Pawn", "Black " .. back[file]}
        for _, kind in ipairs(kinds) do expected[kind] = (expected[kind] or 0) + 1 end
    end
    local unknown
    for token in pairs(snapshot) do
        local kind = types[token]
        if kind then
            expected[kind] = expected[kind] - 1
        elseif unknown then
            return
        else
            unknown = token
        end
    end
    if unknown then
        for kind, count in pairs(expected) do
            if count == 1 then
                types[unknown] = kind
                return
            end
        end
    end
end

local function isStartingPosition(snapshot)
    local types, count = {}, 0
    for token, square in pairs(snapshot) do
        types[token] = pieceAtStart(square)
        if types[token] then count = count + 1 end
    end
    if count ~= 32 then return false, types end
    inferMissingPiece(snapshot, types)
    for token in pairs(snapshot) do
        if not types[token] then return false, types end
    end
    return true, types
end

local function pieceCode(pieceType)
    local color, kind = pieceType:match("^(%a+) (.+)$")
    local codes = {Pawn="p", Knight="n", Bishop="b", Rook="r", Queen="q", King="k"}
    local code = codes[kind]
    return color == "White" and string.upper(code) or code
end

local cachedSquareFolder, cachedPieceFolder
local cachedSquares
local lastGeometryRefreshAt = 0
local GEOMETRY_REFRESH_INTERVAL = 0.5
local function getBoard(forceRefresh)
    if not forceRefresh and cachedSquareFolder and cachedPieceFolder then
        return cachedSquareFolder, cachedPieceFolder
    end
    local gui = child(player, "PlayerGui")
    for _ = 1, 80 do
        local board = child(child(child(gui, "ChessUI"), "Root"), "Board")
        local squares, pieces = child(board, "Squares"), child(board, "Pieces")
        if squares and pieces then
            if squares ~= cachedSquareFolder then
                cachedRank1, cachedFile1 = nil, nil
            end
            cachedSquareFolder, cachedPieceFolder = squares, pieces
            cachedHintFolder = child(board, "Hints")
            return squares, pieces
        end
        wait(0.1)
    end
    error("Chess board not found. Open RoChess first.")
end

local function detectPlayAs()
    local okBoard, squares = pcall(function()
        return select(1, getBoard(false))
    end)
    if not okBoard then return nil end
    -- RoChess currently stores the coordinate labels in an unnamed sibling
    -- Frame under Board; older builds used a named Coords Frame. Search the
    -- board subtree so both layouts work.
    local rank1, file1 = cachedRank1, cachedFile1
    if not rank1 or not file1 then
        local board = squares and squares.Parent
        if board then
            for _, object in ipairs(board:GetDescendants()) do
                if object.Name == "Rank1" then rank1 = object end
                if object.Name == "File1" then file1 = object end
                if rank1 and file1 then break end
            end
        end
        cachedRank1, cachedFile1 = rank1, file1
    end
    if not rank1 or not file1 then return nil end
    local ok, rankText, fileText = pcall(function()
        return tostring(rank1.Text), tostring(file1.Text):lower()
    end)
    if not ok then return nil end
    if rankText == "8" and fileText == "a" then return "White" end
    if rankText == "1" and fileText == "h" then return "Black" end
    return nil
end

local function selectedPlayAs(value)
    if type(value) == "string" then
        local text = value:lower()
        if text == "white" then return "White" end
        if text == "black" then return "Black" end
    elseif type(value) == "number" then
        if value == 0 then return "White" end
        if value == 1 then return "Black" end
    end
    return nil
end

function applyPlayAs(color)
    if color ~= "White" and color ~= "Black" and color ~= "Any" then return end
    local oldColor = PLAY_AS
    PLAY_AS = color
    -- S1..S64 retain their chess-square identity even when the visual board
    -- is rotated for Black. Do not reverse the index here.
    FLIP_BOARD = false
    if oldColor ~= PLAY_AS then
        newGameRequested = true
        boardCenters = {}
        removeArrow()
    end
end

local function sideForAnalysis(actualWhiteToMove)
    if SHOW_OUT_OF_TURN and (PLAY_AS == "White" or PLAY_AS == "Black") then
        return PLAY_AS == "White"
    end
    return actualWhiteToMove
end

local function isPremovePosition(actualWhiteToMove)
    return SHOW_OUT_OF_TURN
        and (PLAY_AS == "White" or PLAY_AS == "Black")
        and (PLAY_AS == "White") ~= actualWhiteToMove
end

local function primaryArrowColor(actualWhiteToMove)
    if isPremovePosition(actualWhiteToMove) then
        return Color3.fromRGB(255, 215, 40)
    end
    return Color3.fromRGB(40, 220, 80)
end

local function getToken(piece)
    local ok, address = pcall(function() return piece.Address end)
    if ok and type(address) == "number" and address > 0 then
        return "address:" .. tostring(address)
    end
    return piece
end

local function refreshBoardGeometry(squareFolder)
    local squares, byIndex, children = {}, {}, squareFolder:GetChildren()
    local usedIndex = {}
    local namedCount = 0
    for _, square in ipairs(children) do
        local index = tonumber(tostring(square.Name):match("^S(%d+)$"))
        if not index then
            local file, rank = tostring(square.Name):lower():match("^([a-h])([1-8])$")
            if file and rank then
                index = (tonumber(rank) - 1) * 8 + (string.byte(file) - string.byte("a") + 1)
            end
        end
        if index and index >= 1 and index <= 64 and not usedIndex[index] then
            local p, size = square.AbsolutePosition, square.AbsoluteSize
            squares[#squares + 1] = {index=index, object=square, x=p.X, y=p.Y, w=size.X, h=size.Y}
            byIndex[index] = squares[#squares]
            usedIndex[index] = true
            namedCount = namedCount + 1
        end
    end
    -- Some RoChess builds rename the 64 square objects. In that layout the
    -- Squares folder itself is ordered from index 1 through index 64.
    if namedCount ~= 64 then
        local boardChildren = {}
        for _, square in ipairs(children) do
            local className = tostring(square.ClassName)
            if className == "Frame" and square.Name ~= "Highlights" and square.Name ~= "Variant" then
                boardChildren[#boardChildren + 1] = square
            end
        end
        if #boardChildren == 64 then
            squares, byIndex = {}, {}
            for index, square in ipairs(boardChildren) do
                local p, size = square.AbsolutePosition, square.AbsoluteSize
                squares[index] = {index=index, object=square, x=p.X, y=p.Y, w=size.X, h=size.Y}
                byIndex[index] = squares[index]
            end
        end
    end
    if #squares ~= 64 and namedCount ~= 64 and #children == 64 then
        squares, byIndex, usedIndex = {}, {}, {}
        for index, square in ipairs(children) do
            local p, size = square.AbsolutePosition, square.AbsoluteSize
            squares[index] = {index=index, object=square, x=p.X, y=p.Y, w=size.X, h=size.Y}
            byIndex[index] = squares[index]
        end
    end
    assert(#squares == 64, "Expected 64 board squares in the Squares folder.")
    local first = byIndex[1]
    local spacing = first and math.min(first.w, first.h) or 0
    if spacing < 4 and byIndex[2] then
        spacing = math.abs(byIndex[2].x - byIndex[1].x)
    end
    if spacing < 4 and byIndex[9] then
        spacing = math.abs(byIndex[9].y - byIndex[1].y)
    end
    if spacing < 4 then
        local nearest = math.huge
        for i = 1, #squares do
            for j = i + 1, #squares do
                local dx, dy = squares[i].x - squares[j].x, squares[i].y - squares[j].y
                local distance = math.sqrt(dx * dx + dy * dy)
                if distance >= 4 and distance < nearest then nearest = distance end
            end
        end
        spacing = nearest
    end
    assert(spacing < math.huge and spacing >= 4, "Could not calculate board spacing.")
    boardCenters = {}
    boardSquareObjects = {}
    for _, square in ipairs(squares) do
        local width = square.w >= 4 and square.w or spacing
        local height = square.h >= 4 and square.h or spacing
        boardCenters[squareName(square.index)] = Vector2.new(square.x + width / 2, square.y + height / 2)
        boardSquareObjects[squareName(square.index)] = square.object
    end
    local firstSquare = byIndex[1]
    local lastSquare = byIndex[64]
    local signature = string.format("%.1f,%.1f,%.1f,%.1f,%.1f,%.1f", firstSquare.x, firstSquare.y, spacing, lastSquare.x, lastSquare.y, #squares)
    saveCalibration(signature)
    cachedSquares, cachedSpacing = squares, spacing
    lastGeometryRefreshAt = tick()
    return squares, spacing
end

local function scan()
    local squareFolder, pieceFolder = getBoard()
    local squares, spacing
    if not cachedSquares or tick() - lastGeometryRefreshAt >= GEOMETRY_REFRESH_INTERVAL then
        squares, spacing = refreshBoardGeometry(squareFolder)
    else
        squares, spacing = cachedSquares, cachedSpacing
    end
    local tokens, occupied = {}, {}
    for _, piece in ipairs(pieceFolder:GetChildren()) do
        if piece.ClassName == "ImageLabel" or piece.ClassName == "ImageButton" then
            local p, nearest, best = piece.AbsolutePosition, nil, math.huge
            for _, square in ipairs(squares) do
                local dx, dy = p.X - square.x, p.Y - square.y
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist < best then nearest, best = square.index, dist end
            end
            assert(nearest and best <= spacing * 0.4, "Piece is moving; wait for animation.")
            local name = squareName(nearest)
            assert(not occupied[name], "Overlapping pieces detected; wait for animation.")
            local token = getToken(piece)
            assert(tokens[token] == nil, "Duplicate piece identity; cannot track reliably.")
            occupied[name], tokens[token] = true, name
        end
    end
    return tokens
end

local function clickPromotionChoice(kind, fallbackCenter)
    if not kind then return true end
    -- RoChess uses image buttons with numeric piece IDs, not text labels.
    -- These IDs are stable: 2=Knight, 3=Bishop, 4=Rook, 5=Queen.
    local choiceNames = {Queen = "Choice5", Knight = "Choice2", Rook = "Choice4", Bishop = "Choice3"}
    local choiceName = choiceNames[tostring(kind)] or choiceNames["Queen"]
    local deadline = tick() + 1.25
    while tick() < deadline do
        local found
        pcall(function()
            local gui = player and player:FindFirstChildOfClass("PlayerGui")
            local chess = gui and gui:FindFirstChild("ChessUI")
            local root = chess and chess:FindFirstChild("Root")
            local board = root and root:FindFirstChild("Board")
            local overlay = board and board:FindFirstChild("Overlay")
            local column = overlay and overlay:FindFirstChild("PromoColumn")
            local object = column and column:FindFirstChild(choiceName)
            if object and object.ClassName == "ImageButton" then
                local pos, size = object.AbsolutePosition, object.AbsoluteSize
                local step = 145
                pcall(function()
                    local square = boardSquareObjects["a1"]
                    local squareSize = square and square.AbsoluteSize
                    if squareSize and squareSize.X > 2 then step = squareSize.X end
                end)
                if pos then
                    local w = (size and size.X > 2) and size.X or step
                    local h = (size and size.Y > 2) and size.Y or step
                    found = Vector2.new(pos.X + w / 2, pos.Y + h / 2)
                end
            end
        end)
        if found then
            local x, y = math.floor(found.X), math.floor(found.Y)
            mousemoveabs(x, y)
            task.wait(0.08)
            mouse1click()
            task.wait(0.12)
            return true
        end
        task.wait(0.03)
    end
    -- Last-resort fallback for a transient UI rebuild. The live lookup above
    -- remains the authoritative path because the column moves for each file.
    if fallbackCenter and tostring(kind) == "Queen" then
        local x, y = math.floor(fallbackCenter.X), math.floor(fallbackCenter.Y)
        mousemoveabs(x, y)
        task.wait(0.08)
        mouse1click()
        task.wait(0.12)
        return true
    end
    return false
end

local function autoMoveBest(fromSquare, toSquare, promotionKind)
    if not AUTO_MOVE or AUTO_DETECT_COLOR then return end
    local selectedSide = PLAY_AS
    local boardSide = whiteToMove and "White" or "Black"
    if selectedSide ~= boardSide then
        initialAnalysisPending = true
        analysisRetryAt = tick() + 0.10
        lastAnalysisFen = nil
        return false
    end
    local function liveCenter(squareName)
        local square = boardSquareObjects[squareName]
        if square then
            local ok, position, size = pcall(function()
                return square.AbsolutePosition, square.AbsoluteSize
            end)
            if ok and position and size and size.X >= 2 and size.Y >= 2 then
                return Vector2.new(position.X + size.X / 2, position.Y + size.Y / 2)
            end
        end
        return boardCenters[squareName]
    end
    -- Refresh the square objects before reading their screen coordinates;
    -- board rotation and new-game layout changes can invalidate cached GUI
    -- positions between analysis and input.
    local before = scan()
    local centerFrom, centerTo = liveCenter(fromSquare), liveCenter(toSquare)
    if not centerFrom or not centerTo or not cachedHintFolder or not cachedSpacing then return end
    local movingToken
    for token, square in pairs(before) do
        if square == fromSquare and pieceTypes[token]
            and pieceTypes[token]:sub(1, 5) == selectedSide then
            movingToken = token
            break
        end
    end
    if not movingToken then return end
    local delayMin = AUTO_MOVE_MIN_DELAY
    local delayMax = AUTO_MOVE_MAX_DELAY
    for token, square in pairs(before) do
        if square == toSquare and pieceTypes[token]
            and pieceTypes[token]:sub(1, 5) ~= selectedSide then
            -- Captures are the most obvious/urgent moves, so use the fast
            -- portion of the user's configured delay range.
            delayMax = AUTO_MOVE_MIN_DELAY
                + (AUTO_MOVE_MAX_DELAY - AUTO_MOVE_MIN_DELAY) * 0.35
            break
        end
    end
    local function click(center)
        if type(setrobloxinput) == "function" then pcall(setrobloxinput, true) end
        local x = math.floor(center.X + calibrationOffsetX)
        local y = math.floor(center.Y + calibrationOffsetY)
        -- Nudge the pointer by a couple of pixels so Matcha/Roblox refreshes
        -- the GUI hit-test, then return to the exact tile center.
        mousemoveabs(x + 2, y + 1)
        task.wait(0.01)
        mousemoveabs(x - 2, y - 1)
        task.wait(0.01)
        mousemoveabs(x, y)
        local usedDelay = autoMoveWait(delayMin, delayMax)
        -- mouse1click is the reliable Matcha hit-test path.  The separate
        -- press/release pair can use a stale GUI target after mousemoveabs.
        mouse1click()
        task.wait(0.05)
        return usedDelay
    end
    click(centerFrom)
    if DEBUG_DETECTION then print("[DBG Input] Source clicked: " .. tostring(fromSquare)) end
    local target = centerTo
    local legal = false
    local hintDeadline = tick() + 1.0
    local sourceRetryAt = tick() + 0.28
    local sourceClicks = 1
    while tick() < hintDeadline and not legal do
        for i = 1, 32 do
            local hint = child(cachedHintFolder, "Hint" .. tostring(i))
            if hint then
                local p = hint.AbsolutePosition
                local size = hint.AbsoluteSize
                local hx = p.X + ((size.X > 0 and size.X or cachedSpacing) / 2)
                local hy = p.Y + ((size.Y > 0 and size.Y or cachedSpacing) / 2)
                local centerMatch = math.abs(hx - target.X) <= cachedSpacing * 0.35
                    and math.abs(hy - target.Y) <= cachedSpacing * 0.35
                local cornerMatch = math.abs(p.X - (target.X - cachedSpacing / 2)) <= cachedSpacing * 0.35
                    and math.abs(p.Y - (target.Y - cachedSpacing / 2)) <= cachedSpacing * 0.35
                if centerMatch or cornerMatch then
                    legal = true
                    break
                end
            end
        end
        if not legal then
            -- The first move can arrive while the board input layer is still
            -- attaching after a new game. Retry the source click only when no
            -- legal hint appeared, so a successful selection is never toggled
            -- off by an unnecessary second click.
            if tick() >= sourceRetryAt and sourceClicks < 3 then
                click(centerFrom)
                sourceClicks = sourceClicks + 1
                sourceRetryAt = tick() + 0.28
            else
                task.wait(0.03)
            end
        end
    end
    if DEBUG_DETECTION then print("[DBG Input] Destination hint " .. tostring(toSquare) .. ": " .. tostring(legal)) end
    if not legal then return false end
    click(centerTo)
    if DEBUG_DETECTION then print("[DBG Input] Destination clicked: " .. tostring(toSquare)) end
    if promotionKind and not clickPromotionChoice(promotionKind, centerTo) then
        return false
    end
    local deadline = tick() + AUTO_MOVE_CONFIRM_WAIT
    while tick() < deadline do
        local ok, after = pcall(scan)
        local promotionArrived = false
        if ok and promotionKind then
            for token, square in pairs(after) do
                if square == toSquare and pieceTypes[token]
                    and pieceTypes[token]:sub(1, 5) == selectedSide
                    and pieceTypes[token]:sub(7) ~= "Pawn" then
                    promotionArrived = true
                    break
                end
            end
        end
        if ok and (after[movingToken] == toSquare or promotionArrived) then
            -- The confirmed local move changes the turn immediately. Do not
            -- wait for a later scan to infer this, or the same side can move
            -- repeatedly from a stale FEN.
            whiteToMove = selectedSide ~= "White"
            initialAnalysisPending = false
            lastAnalysisFen = nil
            return true
        end
        task.wait(0.05)
    end
    return false
end
local function sameSnapshot(a, b)
    for token, square in pairs(a) do
        if b[token] ~= square then return false end
    end
    for token, square in pairs(b) do
        if a[token] ~= square then return false end
    end
    return true
end

local function updateMoveState(move, removed)
    enPassantTarget = "-"
    if not move or not move.piece then return end
    local color, kind, from, to = move.piece:sub(1, 5), move.piece:sub(7), move.from, move.to
    if kind == "King" then
        if color == "White" then castlingRights = castlingRights:gsub("K", ""):gsub("Q", "")
        else castlingRights = castlingRights:gsub("k", ""):gsub("q", "") end
    elseif kind == "Rook" then
        if from == "a1" then castlingRights = castlingRights:gsub("Q", "") end
        if from == "h1" then castlingRights = castlingRights:gsub("K", "") end
        if from == "a8" then castlingRights = castlingRights:gsub("q", "") end
        if from == "h8" then castlingRights = castlingRights:gsub("k", "") end
    end
    for _, gone in ipairs(removed or {}) do
        if gone.piece and gone.piece:sub(7) == "Rook" then
            if gone.from == "a1" then castlingRights = castlingRights:gsub("Q", "") end
            if gone.from == "h1" then castlingRights = castlingRights:gsub("K", "") end
            if gone.from == "a8" then castlingRights = castlingRights:gsub("q", "") end
            if gone.from == "h8" then castlingRights = castlingRights:gsub("k", "") end
        end
    end
    if castlingRights == "" then castlingRights = "-" end
    if kind == "Pawn" then
        local a, b = tonumber(from:sub(2, 2)), tonumber(to:sub(2, 2))
        if a and b and math.abs(b - a) == 2 then enPassantTarget = to:sub(1, 1) .. tostring((a + b) / 2) end
    end
end

local function makeFen(snapshot, pieceTypes, whiteToMove, halfmove, fullmove)
    local board = {}
    for token, square in pairs(snapshot) do if pieceTypes[token] then board[square] = pieceCode(pieceTypes[token]) end end
    local ranks = {}
    for rank = 8, 1, -1 do
        local row, empty = "", 0
        for file = 1, 8 do
            local piece = board[string.char(96 + file) .. tostring(rank)]
            if piece then
                if empty > 0 then row, empty = row .. tostring(empty), 0 end
                row = row .. piece
            else empty = empty + 1 end
        end
        if empty > 0 then row = row .. tostring(empty) end
        ranks[#ranks + 1] = row
    end
    local rights = castlingRights
    if board.e1 ~= "K" then rights = rights:gsub("K", ""):gsub("Q", "") end
    if board.e8 ~= "k" then rights = rights:gsub("k", ""):gsub("q", "") end
    if board.a1 ~= "R" then rights = rights:gsub("Q", "") end
    if board.h1 ~= "R" then rights = rights:gsub("K", "") end
    if board.a8 ~= "r" then rights = rights:gsub("q", "") end
    if board.h8 ~= "r" then rights = rights:gsub("k", "") end
    rights = rights == "" and "-" or rights
    local ep = enPassantTarget
    if ep ~= "-" then
        local epRank = tonumber(ep:sub(2, 2))
        if (whiteToMove and epRank ~= 6) or ((not whiteToMove) and epRank ~= 3) then ep = "-" end
    end
    return table.concat(ranks, "/") .. " " .. (whiteToMove and "w" or "b") .. " " .. rights .. " " .. ep .. " " .. tostring(halfmove) .. " " .. tostring(fullmove)
end

local function debugDetection(snapshot, label, currentHalfmove, currentFullmove)
    if not DEBUG_DETECTION then return end
    local entries = {}
    for token, square in pairs(snapshot or {}) do
        entries[#entries + 1] = tostring(square) .. "=" .. tostring(pieceTypes[token] or "?")
    end
    table.sort(entries)
    local fen = makeFen(snapshot, pieceTypes, whiteToMove, currentHalfmove or 0, currentFullmove or 1)
    print("[DBG Board] " .. tostring(label) .. " pieces=" .. table.concat(entries, ","))
    print("[DBG FEN] " .. tostring(fen) .. " side=" .. (whiteToMove and "White" or "Black") .. " selected=" .. tostring(PLAY_AS))
end

local function positionKey(fen)
    return tostring(fen):match("^(%S+ %S+ %S+ %S+)") or tostring(fen)
end

local function loadCachedFen()
    local result
    pcall(function()
        if isfile(POSITION_CACHE_FILE) then
            local saved = HttpService:JSONDecode(readfile(POSITION_CACHE_FILE))
            if type(saved) == "table" and type(saved.fen) == "string" then
                result = saved.fen
                lastCachedFen = result
            end
        end
    end)
    return result
end

local function saveCachedFen(fen)
    if type(fen) ~= "string" or fen == "" or fen == lastCachedFen then return end
    local ok = pcall(function()
        writefile(POSITION_CACHE_FILE, HttpService:JSONEncode({fen=fen, saved_at=os.time()}))
    end)
    if ok then lastCachedFen = fen end
end

local function recordPosition(snapshot)
    local fen = makeFen(snapshot, pieceTypes, sideForAnalysis(whiteToMove), halfmove, fullmove)
    local premove = isPremovePosition(whiteToMove)
    local key = positionKey(fen)
    positionCounts[key] = (positionCounts[key] or 0) + 1
    return positionCounts[key], key
end

local function positionReady(snapshot)
    local whiteKing, blackKing, typed = 0, 0, 0
    for token, square in pairs(snapshot) do
        local piece = pieceTypes[token]
        if not piece then return false, "unclassified piece" end
        typed = typed + 1
        if piece == "White King" then whiteKing = whiteKing + 1 end
        if piece == "Black King" then blackKing = blackKing + 1 end
    end
    if typed < 2 then return false, "too few pieces" end
    if whiteKing ~= 1 or blackKing ~= 1 then return false, "invalid king count" end
    return true
end

local function showAlternativeArrow(result)
    local alternative = result and result.alternative
    if type(alternative) ~= "string" or alternative == result.bestmove or #alternative < 4 then
        return
    end
    local kind = promotionNames[alternative:sub(5, 5):lower()]
    local label = kind and "PROMOTE TO " .. string.upper(kind) or nil
    showArrow(alternative:sub(1, 2), alternative:sub(3, 4), Color3.fromRGB(70, 140, 255), label)
end

-- A scan can briefly contain only the pieces that have finished animating.
-- Never let that transient snapshot advance the chess state: doing so creates
-- phantom captures, bad FENs, and false repetition counts.  A fresh starting
-- board is allowed through its own position classifier because its token
-- identities may have been recreated by the game UI.
local function snapshotIsComplete(snapshot)
    if type(snapshot) ~= "table" then return false end
    local count, whiteKing, blackKing = 0, 0, 0
    for token in pairs(snapshot) do
        count = count + 1
        local piece = pieceTypes[token]
        if not piece then
            local atStart = isStartingPosition(snapshot)
            return atStart == true
        end
        if piece == "White King" then whiteKing = whiteKing + 1 end
        if piece == "Black King" then blackKing = blackKing + 1 end
    end
    return count >= 2 and whiteKing == 1 and blackKing == 1
end
local function askStockfish(fen, avoidMoves, includeAlternative)
    -- Let the gateway choose the depth for the selected strength.  Sending a
    -- fixed depth here made Low/Medium behave like High, and hard-coding
    -- max_stockfish=false made the Max Stockfish setting ineffective.
    local request = {fen=fen, strength=STRENGTH, style=PLAY_STYLE, engine=ENGINE, analysis_time=0.1, max_stockfish=MAX_STOCKFISH}
    if includeAlternative == nil then includeAlternative = SECOND_MOVE_ENABLED end
    if includeAlternative then request.include_alternative = true end
    if TARGET_ELO then request.target_elo = TARGET_ELO end
    if avoidMoves and #avoidMoves > 0 then request.avoid_moves = avoidMoves end
    local body = HttpService:JSONEncode(request)
    local headers = nil
    headers = { ["X-RoChess-Session"] = ROCHESS_SESSION, ["X-RoChess-Device"] = DEVICE_ID }
    if API_KEY ~= "" then headers["X-API-Key"] = API_KEY end
    local raw = httppost(API_URL, body, "application/json", headers)
    if raw == "" then return nil, "No response from the RoChess gateway" end
    local ok, result = pcall(function() return HttpService:JSONDecode(raw) end)
    if not ok or type(result) ~= "table" then return nil, "Invalid API response: " .. tostring(raw) end
    if not result.bestmove then
        local detail = result.detail or result.error or "API returned no best move"
        if type(detail) == "table" then
            local okDetail, textDetail = pcall(function() return HttpService:JSONEncode(detail) end)
            detail = okDetail and textDetail or "API returned a structured error"
        end
        return nil, tostring(detail)
    end
    return result
end

local function bestMove(fen, snapshot, avoidMoves, includeAlternative)
    if openingActive and OPENING_NAME ~= "Automatic" then
        local line = openingLines[OPENING_NAME]
        local forced = line and line[#moveHistory + 1]
        if forced then
            return {bestmove=forced, backend="opening"}
        end
    end
    return askStockfish(fen, avoidMoves, includeAlternative)
end

local function checkAnnouncement()
    local now = tick()
    if now - lastStatusCheck < STATUS_INTERVAL then return end
    lastStatusCheck = now
    local ok, raw = pcall(function() return httpget(STATUS_URL) end)
    if not ok or raw == "" then return end
    local decoded, result = pcall(function() return HttpService:JSONDecode(raw) end)
    if not decoded or type(result) ~= "table" then return end
    local announcement = tostring(result.announcement or "")
    if announcement ~= "" and announcement ~= lastAnnouncement then
        print("[RoChess Announcement] " .. announcement)
        pcall(function() notify("RoChess Announcement", announcement, 8) end)
    elseif announcement == "" and lastAnnouncement and lastAnnouncement ~= "" then
        print("[RoChess Announcement] Server update complete")
        pcall(function() notify("RoChess", "Server update complete", 5) end)
    end
    lastAnnouncement = announcement
end

local ok, previous = pcall(scan)
if not ok then print("[Chess Detect] Initialization failed: " .. tostring(previous)); return end
showAutoMoveSplash(AUTO_MOVE)
pieceTypes = {}
local known = 0
local unknownTokens = {}
local startedAfterOpening = false
for token, square in pairs(previous) do
    pieceTypes[token] = pieceAtStart(square)
    if pieceTypes[token] then
        known = known + 1
    else
        unknownTokens[#unknownTokens + 1] = token
    end
end

if known == 31 and #unknownTokens == 1 and PLAY_AS ~= "Any" then
    local expected = {}
    local files = {"a", "b", "c", "d", "e", "f", "g", "h"}
    local back = {a="Rook", b="Knight", c="Bishop", d="Queen", e="King", f="Bishop", g="Knight", h="Rook"}
    for _, file in ipairs(files) do
        local types = {"White " .. back[file], "White Pawn", "Black Pawn", "Black " .. back[file]}
        for _, kind in ipairs(types) do expected[kind] = (expected[kind] or 0) + 1 end
    end
    for _, kind in pairs(pieceTypes) do expected[kind] = expected[kind] - 1 end
    local missing
    for kind, count in pairs(expected) do
        if count == 1 then
            if missing then
                missing = nil
                break
            end
            missing = kind
        elseif count ~= 0 then
            missing = nil
            break
        end
    end
    if missing then
        pieceTypes[unknownTokens[1]] = missing
        known = 32
        startedAfterOpening = true
    end
end

local awaitingImport = known ~= 32

whiteToMove = startedAfterOpening and (PLAY_AS == "White") or (not startedAfterOpening)
local halfmove, fullmove = 0, startedAfterOpening and 2 or 1

local cachedFen = loadCachedFen()
if cachedFen and not isStartingPosition(previous) then
    local okCache, cachedPieces, cachedWhiteToMove, cachedRights, cachedEp, cachedHalf, cachedFull = pcall(fenPieces, cachedFen)
    if okCache then
        local matches, count, cachedCount = true, 0, 0
        local currentSquares = {}
        for _ in pairs(cachedPieces) do cachedCount = cachedCount + 1 end
        for _, square in pairs(previous) do
            count = count + 1
            currentSquares[square] = true
            if not cachedPieces[square] then matches = false break end
        end
        for square in pairs(cachedPieces) do
            if not matches or not currentSquares[square] then matches = false break end
        end
        if matches and count >= 2 and count == cachedCount then
            pieceTypes = {}
            for token, square in pairs(previous) do pieceTypes[token] = cachedPieces[square] end
            whiteToMove, castlingRights, enPassantTarget = cachedWhiteToMove, cachedRights, cachedEp
            halfmove, fullmove = cachedHalf, cachedFull
            known = cachedCount
            awaitingImport = false
        end
    end
end
if known == 32 then
    saveCachedFen(makeFen(previous, pieceTypes, whiteToMove, halfmove, fullmove))
end
local initialAnalysisPending = true
local pendingPromotion = nil
local analysisRetryAt = 0
local lastAnalysisFen = nil
local lastAnalysisAt = 0
-- A failed input must not be reissued against the identical position.  This
-- is cleared only when a new stable board snapshot is observed.
local blockedMoveFen = nil
local blockedMoveUci = nil
local blockedMoveAttempts = 0
local rejectedFen = nil
local initialAnalysisEarliest = tick() + 0.12
-- Prevent a second analysis from running between our confirmed move and the
-- opponent's confirmed move.  The board often exposes the two transitions
-- separately, especially during captures and castling animations.
local awaitingOpponentMove = false
local stockfishOnline = true
local previousWasStartingPosition = false

do
    local atStart, startTypes = isStartingPosition(previous)
    previousWasStartingPosition = atStart
end

local function resetForNewGame(snapshot, atStartingPosition, detectedTypes)
    pieceTypes = detectedTypes or {}
    if not detectedTypes then
        for token, square in pairs(snapshot) do pieceTypes[token] = pieceAtStart(square) end
        inferMissingPiece(snapshot, pieceTypes)
    end
    previous = snapshot
    -- A fresh game is White-to-move unless the selected/detected side is Black.
    -- Preserve the actual side-to-move when resetting from a mid-game scan.
    whiteToMove = atStartingPosition and true or (PLAY_AS ~= "Black" and whiteToMove)
    halfmove, fullmove = 0, 1
    castlingRights, enPassantTarget = "KQkq", "-"
    awaitingImport = false
    initialAnalysisPending = true
    initialAnalysisEarliest = tick() + 0.12
    awaitingOpponentMove = false
    analysisRetryAt = tick()
    pendingFen = nil
    pendingPromotion = nil
    positionCounts = {}
    lastMateNoticeKey = nil
    lastPlayedUci = nil
    blockedMoveFen, blockedMoveUci, blockedMoveAttempts = nil, nil, 0
    rejectedFen = nil
    lastProcessedMoveUci = nil
    lastProcessedMoveAt = 0
    lastRepetitionWarningKey = nil
    lastRepetitionWarningCount = 0
    removeArrow()
end

local describeAnalysisError

local function updateStockfishStatus(online, detail)
    if online == stockfishOnline then
        return
    end
    stockfishOnline = online
    if online then
        print("[Stockfish] service is back online")
    else
        local message = describeAnalysisError(detail)
        if detail and tostring(detail) ~= "" then
            message = message .. " (" .. tostring(detail) .. ")"
        end
        print("[Stockfish] " .. message)
        if message ~= "Game over: no legal moves" then
            pcall(function() notify("Stockfish", message, 8) end)
        end
    end
end

local function reportMateDistance(result, fen)
    local mate = tonumber(result and result.mate)
    if not mate then
        lastMateNoticeKey = nil
        if startupSplashMateStatus then startupSplashMateStatus.Visible = false end
        return
    end
    local key = tostring(fen) .. "|" .. tostring(mate)
    if key == lastMateNoticeKey then return end
    lastMateNoticeKey = key
    local moves = math.abs(mate)
    local text
    if mate > 0 then
        if moves == 1 then
            text = "CHECKMATE NEXT MOVE"
        else
            text = "FORCED MATE IN " .. tostring(moves) .. " MOVE" .. (moves == 1 and "" or "S")
        end
    else
        text = "OPPONENT HAS FORCED MATE IN " .. tostring(moves) .. " MOVE" .. (moves == 1 and "" or "S")
    end
    if startupSplashMateStatus then
        startupSplashMateStatus.Text = text
        startupSplashMateStatus.Visible = true
    end
end

describeAnalysisError = function(errorMessage)
    local message = tostring(errorMessage or "No best move returned")
    local lower = string.lower(message)
    if string.find(lower, "no legal moves") or string.find(lower, "no best move") then
        return "Game over: no legal moves"
    elseif string.find(lower, "illegal position") or string.find(lower, "invalid fen") then
        return "Invalid board position: the detected pieces do not form a legal chess position"
    elseif string.find(lower, "timed out") or string.find(lower, "timeout") then
        return "Analysis timed out: Stockfish did not respond in time"
    elseif string.find(lower, "api key") or string.find(lower, "401") then
        return "Authentication failed: the API key is invalid or missing"
    elseif string.find(lower, "no response") or string.find(lower, "service unavailable") or string.find(lower, "502") or string.find(lower, "503") then
        return "Stockfish service is offline or unreachable"
    end
    return "Analysis failed: " .. message
end

local function recommend(snapshot, previewOnly)
    local ready, reason = positionReady(snapshot)
    if not ready then
        analysisRetryAt = tick() + 0.35
        return false
    end
    local analysisWhiteToMove = previewOnly and (PLAY_AS == "White") or (not previewOnly and whiteToMove)
    local expectedColor = analysisWhiteToMove and "White" or "Black"
    local premove = previewOnly or isPremovePosition(whiteToMove)
    local fen = makeFen(snapshot, pieceTypes, analysisWhiteToMove, halfmove, fullmove)
    if rejectedFen == fen then
        analysisRetryAt = tick() + 0.20
        return false
    end
    if blockedMoveFen == fen and blockedMoveAttempts >= 2 then
        analysisRetryAt = tick() + 0.15
        return false
    end
    local result, errorMessage = bestMove(fen, snapshot, nil, not premove)
    -- Never repair an illegal FEN by flipping the side to move.  During a
    -- capture, promotion, or castling animation the board can expose a
    -- transient frame; flipping here can produce a legal-looking move for
    -- the opponent's piece.  Keep the current turn and retry after the next
    -- stable scan instead.
    if not result or not result.bestmove then
        local rejectText = string.lower(tostring(errorMessage or ""))
        if string.find(rejectText, "illegal") or string.find(rejectText, "invalid fen") then
            -- A capture/promotion/castling transition can expose one invalid
            -- frame. Keep the engine online, but suppress this exact FEN until
            -- the board produces a new stable position.
            analysisRetryAt = tick() + 0.12
            rejectedFen = fen
            return false
        end
        updateStockfishStatus(false, errorMessage)
        print("[Chess Detect] " .. describeAnalysisError(errorMessage))
        analysisRetryAt = tick() + 2
        return false
    end
    updateStockfishStatus(true)
    local fromSquare, toSquare = result.bestmove:sub(1, 2), result.bestmove:sub(3, 4)
    local sourceMatchesSide = false
    for token, square in pairs(snapshot) do
        if square == fromSquare and pieceTypes[token]
            and pieceTypes[token]:sub(1, 5) == expectedColor then
            sourceMatchesSide = true
            break
        end
    end
    if not sourceMatchesSide then
        print("[Chess Detect] Ignored move from wrong-colored piece: " .. tostring(result.bestmove))
        rejectedFen = fen
        analysisRetryAt = tick() + 0.15
        return false
    end
    reportMateDistance(result, fen)
    local wantedPiece = "Unknown piece"
    for token, square in pairs(snapshot) do
        if square == fromSquare and pieceTypes[token] then
            wantedPiece = pieceTypes[token]
            break
        end
    end
    local promotion = result.bestmove:sub(5, 5):lower()
    pendingPromotion = nil
    if promotionNames[promotion] then
        pendingPromotion = {from=fromSquare, to=toSquare, kind=promotionNames[promotion]}
    end
    local suffix = promotionNames[promotion] and " (promote to " .. promotionNames[promotion] .. ")" or ""
    local message = string.format("Move %s: %s -> %s%s", wantedPiece, fromSquare, toSquare, suffix)
    removeArrow()
    if not boardCenters[fromSquare] or not boardCenters[toSquare] then
        pcall(scan)
    end
    local promotionLabel = promotionNames[promotion] and "PROMOTE TO " .. string.upper(promotionNames[promotion]) or nil
    showArrow(fromSquare, toSquare, primaryArrowColor(whiteToMove), promotionLabel)
    showPrimaryTileOutlines(fromSquare, toSquare)
    if not premove and SECOND_MOVE_ENABLED and result.alternative and result.alternative ~= result.bestmove then
        local altPromotion = promotionNames[result.alternative:sub(5, 5):lower()]
        local altLabel = altPromotion and "PROMOTE TO " .. string.upper(altPromotion) or nil
        showArrow(result.alternative:sub(1, 2), result.alternative:sub(3, 4), Color3.fromRGB(70, 140, 255), altLabel)
    end
    if not premove then
        task.wait(AUTO_MOVE_ARROW_HOLD)
        local moved = autoMoveBest(fromSquare, toSquare, promotionNames[promotion])
        if not moved then
            if blockedMoveFen == fen and blockedMoveUci == result.bestmove then
                blockedMoveAttempts = blockedMoveAttempts + 1
            else
                blockedMoveFen, blockedMoveUci = fen, result.bestmove
                blockedMoveAttempts = 1
            end
            initialAnalysisPending = true
            analysisRetryAt = tick() + 0.12
            return false
        end
        -- The click is confirmed, so the next analysis must wait for the
        -- opponent's board transition.  Update the logical side immediately
        -- so the initial-analysis path cannot race ahead of the scan loop.
        awaitingOpponentMove = true
        whiteToMove = PLAY_AS == "Black"
    end
    local engineName = ENGINE == "maia" and "Maia" or "Stockfish"
    local backend = result.backend == "opening" and "Opening" or (result.backend == "local" and "Local" or "Stockfish")
    print("[" .. engineName .. " " .. backend .. "] " .. message)
    return true
end

local function settleSnapshot(firstSnapshot)
    local latest = firstSnapshot
    local stableScans = 0
    local deadline = tick() + 0.30
    while stableScans < SETTLE_STABLE_SCANS and tick() < deadline do
        wait(SETTLE_DELAY)
        local ok, nextSnapshot = pcall(scan)
        if not ok then return false, latest end
        if sameSnapshot(latest, nextSnapshot) then
            stableScans = stableScans + 1
        else
            latest = nextSnapshot
            stableScans = 0
        end
    end
    return stableScans >= SETTLE_STABLE_SCANS, latest
end

-- Keep arrow/input locals out of the large board-transition loop. Matcha's
-- Luau compiler has a 200-register limit for one function scope.
local function presentAnalysis(result, confirmed, premove, fen)
    local fromSquare = result.bestmove:sub(1, 2)
    local toSquare = result.bestmove:sub(3, 4)
    local wantedPiece = "Unknown piece"
    for token, square in pairs(confirmed) do
        if square == fromSquare and pieceTypes[token] then
            wantedPiece = pieceTypes[token]
            break
        end
    end
    local promotion = result.bestmove:sub(5, 5):lower()
    local promotionKind = promotionNames[promotion]
    local suffix = promotionKind and " (promote to " .. promotionKind .. ")" or ""
    local message = string.format("Move %s: %s -> %s%s", wantedPiece, fromSquare, toSquare, suffix)
    removeArrow()
    if not boardCenters[fromSquare] or not boardCenters[toSquare] then pcall(scan) end
    showArrow(fromSquare, toSquare, primaryArrowColor(whiteToMove), promotionKind and "PROMOTE TO " .. string.upper(promotionKind) or nil)
    showPrimaryTileOutlines(fromSquare, toSquare)
    if not premove and SECOND_MOVE_ENABLED then showAlternativeArrow(result) end
    if not premove then
        task.wait(AUTO_MOVE_ARROW_HOLD)
        if not autoMoveBest(fromSquare, toSquare, promotionKind) then
            if blockedMoveFen == fen and blockedMoveUci == result.bestmove then
                blockedMoveAttempts = blockedMoveAttempts + 1
            else
                blockedMoveFen, blockedMoveUci = fen, result.bestmove
                blockedMoveAttempts = 1
            end
            initialAnalysisPending = true
            analysisRetryAt = tick() + 0.12
            previous = confirmed
            return true
        end
        awaitingOpponentMove = true
        whiteToMove = PLAY_AS == "Black"
    end
    local engineName = ENGINE == "maia" and "Maia" or "Stockfish"
    local backend = result.backend == "opening" and "Opening" or (result.backend == "local" and "Local" or "Stockfish")
    print("[" .. engineName .. " " .. backend .. "] " .. message)
    return false
end

local function runDetectionLoop()
while sessionAlive and _G.__ROCHESS_SESSION == ROCHESS_SESSION do
    local autoMoveKeyDown = false
    pcall(function() autoMoveKeyDown = iskeypressed(AUTO_MOVE_HOTKEY) end)
    if autoMoveKeyDown and not autoMoveKeyWasDown then
        AUTO_MOVE = not AUTO_MOVE
        if AUTO_MOVE then
            -- Turning auto-move on must re-arm the analysis loop immediately;
            -- otherwise the initial position can remain marked as already
            -- processed and the first move is never submitted.
            initialAnalysisPending = true
            analysisRetryAt = 0
            lastAnalysisFen = nil
            blockedMoveFen = nil
            blockedMoveUci = nil
            blockedMoveAttempts = 0
        else
            initialAnalysisPending = false
        end
        showAutoMoveSplash(AUTO_MOVE)
        pcall(function() notify("RoChess", "Auto-move " .. (AUTO_MOVE and "enabled" or "disabled"), 3) end)
    end
    autoMoveKeyWasDown = autoMoveKeyDown
    local autoMoveDelayKeyDown = false
    pcall(function() autoMoveDelayKeyDown = iskeypressed(AUTO_MOVE_DELAY_HOTKEY) end)
    if autoMoveDelayKeyDown and not autoMoveDelayKeyWasDown then
        AUTO_MOVE_DELAY_ENABLED = not AUTO_MOVE_DELAY_ENABLED
        showAutoMoveSplash(AUTO_MOVE)
    end
    autoMoveDelayKeyWasDown = autoMoveDelayKeyDown
    local gameOver = gameOverLatched
    if tick() - lastGameOverCheck >= gameOverCheckInterval then
        lastGameOverCheck = tick()
        gameOver = gameOverDetected()
    end
    if gameOver then
        if not gameOverLatched then
            gameOverLatched = true
            AUTO_MOVE = false
            initialAnalysisPending = false
            removeArrow()
            showAutoMoveSplash(false)
        end
    else
        if gameOverLatched and AUTO_START_AUTO_MOVE then
            AUTO_MOVE = true
            initialAnalysisPending = true
            analysisRetryAt = 0
            lastAnalysisFen = nil
            blockedMoveFen, blockedMoveUci, blockedMoveAttempts = nil, nil, 0
            showAutoMoveSplash(true)
        end
        gameOverLatched = false
    end
    autoQueueStep(gameOver)
    checkAnnouncement()
    if customUI and useCustomUI then customUI:step() end
    if not useCustomUI and UI and UI.GetValue then
        local selected = selectedPlayAs(UI.GetValue("chess_play_as"))
        if selected and lastPlayAsSelection == nil then
            lastPlayAsSelection = selected
            -- White is the default UI value, so preserve automatic detection
            -- for it. Black on the initial screen is an explicit useful
            -- choice and must not be discarded before the first scan.
            if selected == "Black" then
                colorManualOverride = true
                AUTO_DETECT_COLOR = false
                applyPlayAs(selected)
            end
        elseif selected and selected ~= lastPlayAsSelection then
            lastPlayAsSelection = selected
            colorManualOverride = true
            AUTO_DETECT_COLOR = false
            applyPlayAs(selected)
        end
    end
    if analysisRefreshRequested then
        removeArrow()
        initialAnalysisPending = true
        analysisRetryAt = 0
        initialAnalysisEarliest = tick()
        analysisRefreshRequested = false
    end
    if AUTO_DETECT_COLOR and tick() - lastColorDetectAt >= COLOR_DETECT_INTERVAL then
        lastColorDetectAt = tick()
        local detected = detectPlayAs()
        if detected then
            if detected == colorCandidate then
                colorCandidateCount = (colorCandidateCount or 0) + 1
            else
                colorCandidate, colorCandidateCount = detected, 1
            end
            if colorCandidateCount >= 2 then
                if detected ~= PLAY_AS then
                    -- Automatic detection must not trigger the manual
                    -- new-game reset; it only changes the selected side.
                    PLAY_AS = detected
                    -- A newly detected Black game still starts with White to
                    -- move.  Prime the initial Black recommendation for the
                    -- arrows, but never treat it as Black's turn for input.
                    if detected == "Black" and previousWasStartingPosition then
                        whiteToMove = true
                    end
                    FLIP_BOARD = false
                    boardCenters = {}
                    cachedSquares = nil
                    cachedSpacing = nil
                    -- A side change normally accompanies a resign/new game.
                    -- Do not reuse token-to-piece identities from the prior
                    -- board; doing so can turn e1 into a stale Queen, etc.
                    pieceTypes = {}
                    previous = {}
                    previousWasStartingPosition = false
                    newGameRequested = true
                    awaitingOpponentMove = false
                    blockedMoveFen, blockedMoveUci, blockedMoveAttempts = nil, nil, 0
                    rejectedFen = nil
                    lastProcessedMoveUci, lastProcessedMoveAt = nil, 0
                    lastPlayedUci = nil
                    -- A previous mid-game restore can leave the import gate
                    -- active across a new game.  Once the side detector has
                    -- identified the current board, the normal stable-scan
                    -- path must be allowed to initialize it again.
                    awaitingImport = false
                    pendingFen = nil
                    positionCounts = {}
                    lastMateNoticeKey = nil
                    whiteToMove = true
                    halfmove, fullmove = 0, 1
                    castlingRights, enPassantTarget = "KQkq", "-"
                    lastAnalysisFen = nil
                    removeArrow()
                    print("[Chess Detect] Automatically detected player color: " .. PLAY_AS)
                end
                -- Lock only after two matching reads from the same board.
                AUTO_DETECT_COLOR = false
                if detected == "Black" then analysisRetryAt = 0 end
                removeArrow()
                initialAnalysisPending = true
                analysisRetryAt = 0
                initialAnalysisEarliest = tick() + 0.15
                lastAnalysisFen = nil
            end
        end
    end
    wait(SCAN_DELAY)
    local success, current = pcall(scan)
    if success and calibrationActive then
        updateVisualCalibration()
        continue
    end
    if newGameRequested and success then
        -- Re-arm all gates before classifying the first board of the new game.
        -- This is especially important after several completed games, where
        -- the prior game may have left the analysis loop waiting for an
        -- opponent transition or latched on game-over.
        awaitingImport = false
        pendingFen = nil
        awaitingOpponentMove = false
        gameOverLatched = false
        initialAnalysisPending = true
        analysisRetryAt = 0
        lastAnalysisFen = nil
        removeArrow()
    end
    if openingRefreshRequested and success then
        local atStart, detectedTypes = isStartingPosition(current)
        if atStart then
            resetForNewGame(current, true, detectedTypes)
            initialAnalysisPending = true
            analysisRetryAt = tick()
        else
            openingActive = false
        end
        openingRefreshRequested = false
        newGameRequested = false
        continue
    end
    if success then
        local atStartingPosition, detectedTypes = isStartingPosition(current)
        if atStartingPosition and not previousWasStartingPosition and not newGameRequested then
            if not colorManualOverride then
                AUTO_DETECT_COLOR = true
                colorCandidate, colorCandidateCount = nil, 0
                cachedRank1, cachedFile1 = nil, nil
            end
            resetForNewGame(current, true, detectedTypes)
            previousWasStartingPosition = true
            continue
        end
        previousWasStartingPosition = atStartingPosition
    end
    if newGameRequested and success then
        moveHistory = {}
        openingActive = OPENING_NAME ~= "Automatic"
        pieceTypes = {}
        local atStartingPosition = true
        for token, square in pairs(current) do
            pieceTypes[token] = pieceAtStart(square)
            if not pieceTypes[token] then atStartingPosition = false end
        end
        inferMissingPiece(current, pieceTypes)
        if atStartingPosition then
            local count = 0
            for _ in pairs(pieceTypes) do count = count + 1 end
            atStartingPosition = count == 32
        end
        positionCounts = {}
        lastMateNoticeKey = nil
        lastPlayedUci = nil
        lastProcessedMoveUci, lastProcessedMoveAt = nil, 0
        previous = current
        if atStartingPosition then
            whiteToMove = true
        elseif PLAY_AS == "Black" then
            whiteToMove = false
        else
            whiteToMove = true
        end
        halfmove, fullmove = 0, 1
        castlingRights, enPassantTarget = "KQkq", "-"
        awaitingImport = false
        initialAnalysisPending = true
        awaitingOpponentMove = false
        pendingFen = nil
        importStatus = "New game ready"
        removeArrow()
        newGameRequested = false
        previousWasStartingPosition = atStartingPosition
        continue
    end
    if pendingFen and success then
        local imported, position, side, rights, ep, importedHalf, importedFull = pcall(fenPieces, pendingFen)
        if imported then
            pieceTypes = {}
            for token, square in pairs(current) do
                assert(position[square], "Imported FEN does not match the visible board")
                pieceTypes[token] = position[square]
            end
            castlingRights, enPassantTarget = rights, ep
            halfmove, fullmove = importedHalf, importedFull
            previous = current
            whiteToMove = side
            positionCounts = {}
            lastMateNoticeKey = nil
            lastPlayedUci = nil
            lastProcessedMoveUci, lastProcessedMoveAt = nil, 0
            recordPosition(current)
            awaitingImport = false
            initialAnalysisPending = true
            importStatus = "Position imported"
            print("[Chess] Position imported successfully")
            removeArrow()
        else
            importStatus = "Invalid FEN"
        end
        pendingFen = nil
        continue
    end
    if awaitingImport and success then
        -- The first post-execution scan can be incomplete while pieces are
        -- still being recreated. Retry the validated cache on later scans.
        if cachedFen then
            local okCache, cachedPieces, cachedWhiteToMove, cachedRights, cachedEp, cachedHalf, cachedFull = pcall(fenPieces, cachedFen)
            if okCache then
                local currentSquares, count, cachedCount = {}, 0, 0
                for _ in pairs(cachedPieces) do cachedCount = cachedCount + 1 end
                for _, square in pairs(current) do count = count + 1; currentSquares[square] = true end
                local matches = count == cachedCount
                for square in pairs(cachedPieces) do if not currentSquares[square] then matches = false; break end end
                if matches then
                    pieceTypes = {}
                    for token, square in pairs(current) do pieceTypes[token] = cachedPieces[square] end
                    previous = current
                    whiteToMove, castlingRights, enPassantTarget = cachedWhiteToMove, cachedRights, cachedEp
                    halfmove, fullmove = cachedHalf, cachedFull
                    awaitingImport = false
                    initialAnalysisPending = true
                    analysisRetryAt = tick()
                    importStatus = "Cached position restored"
                end
            end
        end
        if not awaitingImport then continue end
        local candidateTypes, completeStartingBoard = {}, true
        for token, square in pairs(current) do
            candidateTypes[token] = pieceAtStart(square)
            if not candidateTypes[token] then completeStartingBoard = false end
        end
        if completeStartingBoard then
            inferMissingPiece(current, candidateTypes)
            local count = 0
            for token in pairs(candidateTypes) do
                if candidateTypes[token] then count = count + 1 end
            end
            if count == 32 then
                pieceTypes = candidateTypes
                previous = current
                whiteToMove = true
                positionCounts = {}
                lastPlayedUci = nil
                lastProcessedMoveUci, lastProcessedMoveAt = nil, 0
                recordPosition(current)
                halfmove, fullmove = 0, 1
                castlingRights, enPassantTarget = "KQkq", "-"
                awaitingImport = false
                initialAnalysisPending = true
                analysisRetryAt = tick()
                importStatus = "Starting position detected"
                print("[Chess Detect] Starting position detected")
            end
        end
        if awaitingImport then
            continue
        end
    elseif awaitingImport then
        continue
    end
    -- Do not analyze or process moves from a partially rendered board.  The
    -- scan loop will retry after the animation/UI rebuild completes.
    if success and not snapshotIsComplete(current) then
        analysisRetryAt = tick() + SETTLE_DELAY
        continue
    end
    if initialAnalysisPending and not awaitingOpponentMove then
        local shouldAnalyze = not AUTO_DETECT_COLOR and (SHOW_OUT_OF_TURN or PLAY_AS == "Any"
            or (PLAY_AS == "White" and whiteToMove)
            or (PLAY_AS == "Black" and not whiteToMove)
            or (AUTO_MOVE and PLAY_AS == "Black" and whiteToMove))
        if shouldAnalyze then
            -- When showing an out-of-turn recommendation, always request the
            -- selected side's position.  The old expression only handled
            -- Black, so White could receive a legal Black move when Premove
            -- was enabled.
            local previewOnly = (SHOW_OUT_OF_TURN and (
                (PLAY_AS == "White" and not whiteToMove)
                or (PLAY_AS == "Black" and whiteToMove)
            )) or (AUTO_MOVE and PLAY_AS == "Black" and whiteToMove)
            if tick() >= initialAnalysisEarliest and tick() >= analysisRetryAt and recommend(previous, previewOnly) then
                initialAnalysisPending = false
            end
        else
            -- Keep the initial analysis pending while waiting for the
            -- opponent's first move. Black starts with White to move, so
            -- cancelling here permanently skipped the first Black analysis.
            initialAnalysisPending = true
        end
    end
    if success and not sameSnapshot(previous, current) then
        local stable, confirmed = settleSnapshot(current)
        if stable then
            -- Any stable board change permits a fresh candidate.  A failed
            -- click is quarantined only for the unchanged position.
            blockedMoveFen, blockedMoveUci, blockedMoveAttempts = nil, nil, 0
            if rejectedFen then
                rejectedFen = nil
            end
            local moved, capture = {}, false
            local added, removed = {}, {}
            for token, newSquare in pairs(confirmed) do
                local oldSquare = previous[token]
                if oldSquare and oldSquare ~= newSquare then
                    moved[#moved + 1] = {token=token, from=oldSquare, to=newSquare, piece=pieceTypes[token]}
                elseif not oldSquare then
                    added[#added + 1] = {token=token, to=newSquare}
                end
            end
            for token in pairs(previous) do
                if not confirmed[token] then
                    capture = true
                    removed[#removed + 1] = {token=token, from=previous[token], piece=pieceTypes[token]}
                    pieceTypes[token] = nil
                end
            end
            -- Castling can be rendered in two frames: the king moves first,
            -- then the rook. Do not process the intermediate king-only frame
            -- as a complete turn, or the rook frame will toggle the turn back.
            local castleStillAnimating = false
            for _, candidate in ipairs(moved) do
                local isWhiteCastle = candidate.piece == "White King" and candidate.from == "e1" and (candidate.to == "g1" or candidate.to == "c1")
                local isBlackCastle = candidate.piece == "Black King" and candidate.from == "e8" and (candidate.to == "g8" or candidate.to == "c8")
                if isWhiteCastle or isBlackCastle then
                    local rookFrom, rookTo
                    if candidate.to == "g1" then rookFrom, rookTo = "h1", "f1"
                    elseif candidate.to == "c1" then rookFrom, rookTo = "a1", "d1"
                    elseif candidate.to == "g8" then rookFrom, rookTo = "h8", "f8"
                    else rookFrom, rookTo = "a8", "d8" end
                    local rookArrived = false
                    for token, square in pairs(confirmed) do
                        if square == rookTo and pieceTypes[token] and pieceTypes[token]:sub(7) == "Rook" then
                            rookArrived = true
                            break
                        end
                    end
                    if not rookArrived then castleStillAnimating = true end
                end
            end
            if castleStillAnimating then
                wait(SETTLE_DELAY)
                continue
            end
            -- A board update may not produce exactly one `moved` record:
            -- captures remove a token, castling can move two tokens, and a
            -- promotion can replace a pawn token.  While waiting after our
            -- move, any stable change involving an opposing-color token is
            -- enough to unlock analysis.
            if awaitingOpponentMove then
                local opponentTransition = false
                for _, candidate in ipairs(moved) do
                    if candidate.piece and candidate.piece:sub(1, 5) ~= PLAY_AS then
                        opponentTransition = true
                        break
                    end
                end
                if not opponentTransition then
                    for _, gone in ipairs(removed) do
                        if gone.piece and gone.piece:sub(1, 5) ~= PLAY_AS then
                            opponentTransition = true
                            break
                        end
                    end
                end
                if opponentTransition then
                    awaitingOpponentMove = false
                    whiteToMove = PLAY_AS ~= "Black"
                    initialAnalysisPending = true
                    analysisRetryAt = 0
                end
            end
            local promotionCandidate = (#added == 1)
            if promotionCandidate then
                local destinationRank = tonumber(added[1].to:sub(2, 2))
                promotionCandidate = destinationRank == 1 or destinationRank == 8
                if promotionCandidate then
                    local hasPawnRemoval = false
                    for _, gone in ipairs(removed) do
                        if gone.piece and gone.piece:find("Pawn") then
                            hasPawnRemoval = true
                            break
                        end
                    end
                    promotionCandidate = hasPawnRemoval
                end
            end
            if #moved > 1 and not promotionCandidate then
                previous = confirmed
                if PLAY_AS == "White" then
                    whiteToMove = true
                elseif PLAY_AS == "Black" then
                    whiteToMove = false
                end
                initialAnalysisPending = true
                analysisRetryAt = 0
                moved = {}
            end
            local promotionWasDetected = false
            if (#moved == 0 or promotionCandidate) and #added == 1 then
                local promoted = added[1]
                local promotionFrom, promotionColor, promotionKind
                for _, gone in ipairs(removed) do
                    local rank = tonumber(promoted.to:sub(2, 2))
                    if gone.piece and gone.piece:find("Pawn")
                        and (rank == 1 or rank == 8)
                        and (not pendingPromotion or pendingPromotion.to == promoted.to) then
                        promotionFrom = gone.from
                        promotionColor = gone.piece:sub(1, 5)
                        promotionKind = pendingPromotion and pendingPromotion.kind or "Queen"
                        break
                    end
                end
                if promotionFrom then
                    pieceTypes[promoted.token] = promotionColor .. " " .. promotionKind
                    moved[1] = {
                        token=promoted.token,
                        from=promotionFrom,
                        to=promoted.to,
                        piece=promotionColor .. " " .. promotionKind
                    }
                    pendingPromotion = nil
                    promotionWasDetected = true
                end
            end
            if #moved > 0 then
                local move = moved[1]
                local castled = false
                if #moved > 1 then
                    local expectedColor = whiteToMove and "White" or "Black"
                    local matchedTurn = false
                    local kingMove, rookMove
                    for _, candidate in ipairs(moved) do
                        if candidate.piece and candidate.piece:sub(7) == "King" then kingMove = candidate end
                        if candidate.piece and candidate.piece:sub(7) == "Rook" then rookMove = candidate end
                    end
                    if kingMove and rookMove then
                        local validCastle = (kingMove.from == "e1" and (kingMove.to == "g1" or kingMove.to == "c1") and kingMove.piece == "White King")
                            or (kingMove.from == "e8" and (kingMove.to == "g8" or kingMove.to == "c8") and kingMove.piece == "Black King")
                        if validCastle then
                            move = kingMove
                            castled = true
                            matchedTurn = true
                        end
                    end
                    for _, candidate in ipairs(moved) do
                        if not matchedTurn and candidate.piece and candidate.piece:sub(1, 5) == expectedColor then
                            move = candidate
                            matchedTurn = true
                            break
                        end
                    end
                    if not matchedTurn then
                        for _, candidate in ipairs(moved) do
                            if candidate.piece and candidate.piece:sub(7) == "King" then
                                move = candidate
                                break
                            end
                        end
                    end
                end
                if move.piece == "White King" and move.from == "e1" and (move.to == "g1" or move.to == "c1") then
                    castled = true
                elseif move.piece == "Black King" and move.from == "e8" and (move.to == "g8" or move.to == "c8") then
                    castled = true
                end
                local wasPawn = move.piece and (move.piece:find("Pawn") ~= nil or promotionWasDetected)
                if wasPawn then
                    local destinationRank = tonumber(move.to:sub(2, 2))
                    if destinationRank == 1 or destinationRank == 8 then
                        local color = move.piece:sub(1, 5)
                        pieceTypes[move.token] = color .. " Queen"
                        pendingPromotion = nil
                    end
                end
                updateMoveState(move, removed)
                if castled then
                    if move.piece == "White King" then
                        castlingRights = castlingRights:gsub("K", ""):gsub("Q", "")
                    else
                        castlingRights = castlingRights:gsub("k", ""):gsub("q", "")
                    end
                    if castlingRights == "" then castlingRights = "-" end
                end
                local playedUci = move.from .. move.to
                if openingActive and OPENING_NAME ~= "Automatic" then
                    local line = openingLines[OPENING_NAME]
                    local expected = line and line[#moveHistory + 1]
                    if expected ~= playedUci then
                        openingActive = false
                        print("[Chess] Opening line ended: opponent deviated")
                    else
                        moveHistory[#moveHistory + 1] = playedUci
                    end
                end
                if playedUci == lastProcessedMoveUci and tick() - lastProcessedMoveAt < 2 then
                    -- The board can expose the same completed animation twice.
                    -- Ignore the duplicate before changing turn/FEN state.
                    previous = confirmed
                    continue
                end
                lastProcessedMoveUci = playedUci
                lastProcessedMoveAt = tick()
                whiteToMove = not (move.piece and move.piece:sub(1, 5) == "White")
                if PLAY_AS == "Black" and move.piece and move.piece:sub(1, 5) == "White" then
                    whiteToMove = false
                    initialAnalysisPending = true
                    analysisRetryAt = 0
                end
                if awaitingOpponentMove and move.piece
                    and move.piece:sub(1, 5) ~= PLAY_AS then
                    awaitingOpponentMove = false
                end
                if wasPawn or capture then
                    halfmove = 0
                else
                    halfmove = halfmove + 1
                end
                if whiteToMove then
                    fullmove = fullmove + 1
                end
                lastPlayedUci = playedUci
                debugDetection(confirmed, "after turn update", halfmove, fullmove)
                local repetitionCount, repetitionKey = recordPosition(confirmed)
                saveCachedFen(makeFen(confirmed, pieceTypes, whiteToMove, halfmove, fullmove))
                if repetitionCount >= 2 and (repetitionKey ~= lastRepetitionWarningKey or repetitionCount ~= lastRepetitionWarningCount) then
                    lastRepetitionWarningKey = repetitionKey
                    lastRepetitionWarningCount = repetitionCount
                    if repetitionCount >= 3 then
                        print("[Chess] Threefold repetition detected; avoiding the previous move")
                    else
                        print("[Chess] Repetition detected; position seen twice")
                    end
                end
                local yourTurn = SHOW_OUT_OF_TURN or PLAY_AS == "Any"
                    or (PLAY_AS == "White" and whiteToMove)
                    or (PLAY_AS == "Black" and not whiteToMove)
                if not yourTurn then
                    previous = confirmed
                    continue
                end
                if yourTurn then
                    local ready = positionReady(confirmed)
                    local result, errorMessage
                    if ready then
                        local fen = makeFen(confirmed, pieceTypes, sideForAnalysis(whiteToMove), halfmove, fullmove)
                        local premove = isPremovePosition(whiteToMove)
                        local avoidMoves = repetitionCount >= 2 and lastPlayedUci and {lastPlayedUci} or nil
                        if fen == lastAnalysisFen and tick() - lastAnalysisAt < 3 then
                            result = nil
                        else
                            lastAnalysisFen = fen
                            lastAnalysisAt = tick()
                            if rejectedFen ~= fen
                                and (blockedMoveFen ~= fen or blockedMoveAttempts < 2) then
                                result, errorMessage = bestMove(fen, confirmed, avoidMoves, not premove)
                            end
                        end
                    end
                    if result then
                        local fresh, latest = pcall(scan)
                        if not fresh or not sameSnapshot(confirmed, latest) then
                            result = nil
                        end
                    end
                    if result then
                        updateStockfishStatus(true)
                        if type(result.bestmove) ~= "string" or #result.bestmove < 4 then
                            print("[Chess Detect] Ignored malformed Stockfish move: " .. tostring(result.bestmove))
                            initialAnalysisPending = true
                            analysisRetryAt = tick() + 0.15
                            result = nil
                        end
                    end
                    if result then
                        local fromSquare = result.bestmove:sub(1, 2)
                        local toSquare = result.bestmove:sub(3, 4)
                        if DEBUG_DETECTION then
                            print("[DBG Move] best=" .. tostring(result.bestmove) .. " source=" .. tostring(fromSquare) .. " target=" .. tostring(toSquare))
                        end
                        local expectedColor = sideForAnalysis(whiteToMove) and "White" or "Black"
                        local sourceMatchesSide = false
                        for token, square in pairs(confirmed) do
                            if square == fromSquare and pieceTypes[token]
                                and pieceTypes[token]:sub(1, 5) == expectedColor then
                                sourceMatchesSide = true
                                break
                            end
                        end
                        if not sourceMatchesSide then
                            print("[Chess Detect] Ignored wrong-colored result: " .. tostring(result.bestmove))
                            initialAnalysisPending = true
                            analysisRetryAt = tick() + 0.15
                            result = nil
                        end
                    end
                    if result then
                        if presentAnalysis(result, confirmed, premove, fen) then continue end
                    elseif errorMessage then
                        local errorText = string.lower(tostring(errorMessage))
                        if string.find(errorText, "illegal") or string.find(errorText, "invalid fen") then
                            rejectedFen = fen
                            initialAnalysisPending = true
                            analysisRetryAt = tick() + 0.12
                        else
                            updateStockfishStatus(false, errorMessage)
                            print("[Chess Detect] " .. describeAnalysisError(errorMessage))
                        end
                    end
                end
            end
            previous = confirmed
            previousWasStartingPosition = false
        end
    end
end
end

runDetectionLoop()





