-- ============================================================================
-- JackpotPanel.lua  六角蜂巢共振核 & 炉芯逐级超频舱（3D 机台前沿下方）
--   · 左：7 格六边形蜂巢共振核（1 中心主核 + 6 外圈晶槽；外圈与中心同徽章共振触发 1.5x~100x）
--   · 右：金库宝池（超级金库大号滚动数字 + 黄金/惊喜预估 + 7 颗六角晶核 + 养分飘字）
--   · 炉芯超频：7 颗晶核集满后切换为 3 阶炉芯逐级充能攀升（惊喜 → 黄金 → 超级 / 升阶 ×2~×3）
--   · 全屏层：炉芯超频横幅、超频升阶、倾泻时屏幕中央巨额数字滚动
-- ============================================================================

local Config = require("game/Config")
local Skin = require("game/Skin")
local Fx = require("game/Fx")
local Number = require("game/Number")
local Art = require("game/Art")

local C = Skin.C
local Col = Skin.Col
local floor, min, max, cos, sin, abs, pi = math.floor, math.min, math.max, math.cos, math.sin, math.abs, math.pi
local OutlinedText, SetAdditive, Rainbow, EstTextW =
    Fx.OutlinedText, Fx.SetAdditive, Fx.Rainbow, Fx.EstTextW

local JP = Config.JACKPOT
local LINES = Config.SLOT_LINES
local JP_SYM = Config.SLOT_JP_SYMBOL

-- 颜色常量（全部经 Skin.Col 缓存，绘制热路径严禁现写 RGB 字面量）
local INK = { 10, 8, 26 }
local PANEL_TOP = { 18, 24, 56 }
local PANEL_BOT = { 8, 12, 34 }
local WELL = { 8, 12, 30 }
local GOLD_DEEP = { 196, 120, 20 }
local CHEST_BODY_TOP, CHEST_BODY_BOT = { 176, 92, 40 }, { 110, 52, 22 }
local CHEST_LID_TOP = { 255, 226, 110 }
local HEX_BG_TOP = { 24, 30, 66 }
local HEX_BG_BOT = { 11, 14, 36 }
local HEX_CORE_TOP = { 56, 30, 102 }
local HEX_CORE_BOT = { 20, 12, 50 }
local HEX_RIM = { 84, 126, 192 }
local HEX_CORE_RIM = { 255, 208, 72 }
local CONDUIT_DIM = { 48, 66, 112 }
local LAMP_OFF, LAMP_NEXT, LAMP_RIM_OFF = { 44, 40, 70 }, { 120, 90, 20 }, { 90, 86, 130 }
local NO_REELS = {}

-- 预计算六角网格几何常量（1=中心主核，2..7=外圈顺时针：上/右上/右下/下/左下/左上）
local COS6, SIN6 = {}, {}
for i = 0, 5 do
    local a = i * (pi / 3)
    COS6[i + 1] = cos(a)
    SIN6[i + 1] = sin(a)
end
local RING_DX, RING_DY = {}, {}
for i = 0, 5 do
    local a = -pi * 0.5 + i * (pi / 3)
    RING_DX[i + 1] = cos(a)
    RING_DY[i + 1] = sin(a)
end

local HEX_DRAW_ORDER = { 2, 3, 4, 5, 6, 7, 1 }
local HEX_LOCK_NORMAL = { 0.86, 0.14, 0.24, 0.34, 0.44, 0.54, 0.64 }
local HEX_LOCK_REACH  = { 0.96, 0.08, 0.15, 0.22, 0.29, 0.36, 0.43 }
local SURGE_CONDUITS = {
    { 5, 6, 0.12 }, { 5, 4, 0.12 },
    { 6, 7, 0.48 }, { 4, 3, 0.48 },
    { 7, 2, 0.84 }, { 3, 2, 0.84 },
}
local SURGE_CELLS = {
    { idx = 5, stage = 1, sym = JP_SYM, label = "惊喜" },
    { idx = 6, stage = 1, sym = 1,      label = nil },
    { idx = 4, stage = 1, sym = 1,      label = nil },
    { idx = 7, stage = 2, sym = 4,      label = "黄金" },
    { idx = 3, stage = 2, sym = 4,      label = "黄金" },
    { idx = 2, stage = 3, sym = 5,      label = "超级" },
}

local JackpotPanel = {}

function JackpotPanel.New()
    return {
        shownPool = 0.0,
        poolKey = -1, poolTxt = "",
        tierKey = -1, tierTxt = "",
        lastPool = 0.0, feedAcc = 0.0, feedT = 0,
        feedPops = {},
        lampFlash = { 0, 0, 0, 0, 0, 0, 0 },
        lastLamps = 0,
        hexLock = { true, true, true, true, true, true, true },
        hexPop = { 0, 0, 0, 0, 0, 0, 0 },
        hexX = { 0, 0, 0, 0, 0, 0, 0 },
        hexY = { 0, 0, 0, 0, 0, 0, 0 },
        sideKey = "", sideTxt = "",
        relShown = 0.0, relKey = -1, relTxt = "",
        bannerKey = "", bannerTxt = "",
        hintKey = -2, hintTxt = "",
        rect = { x = 0, y = 0, w = 0, h = 0 },
    }
end

local function Money(v)
    return "¥" .. Number.FormatCompact(max(0, v or 0))
end

local function HasSprite(key) return Skin.SPRITES[key] ~= nil end

local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function HexPath(nvg, cx, cy, r)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx + COS6[1] * r, cy + SIN6[1] * r)
    for i = 2, 6 do
        nvgLineTo(nvg, cx + COS6[i] * r, cy + SIN6[i] * r)
    end
    nvgClosePath(nvg)
end

local function ChamferRectPath(nvg, x, y, w, h, ch)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + ch, y)
    nvgLineTo(nvg, x + w - ch, y)
    nvgLineTo(nvg, x + w, y + ch)
    nvgLineTo(nvg, x + w, y + h - ch)
    nvgLineTo(nvg, x + w - ch, y + h)
    nvgLineTo(nvg, x + ch, y + h)
    nvgLineTo(nvg, x, y + h - ch)
    nvgLineTo(nvg, x, y + ch)
    nvgClosePath(nvg)
end

local function ComputeHexLayout(st, gx, gy, gs, u, k)
    local gap = 2.6 * u * k
    local hexR = (gs - 2 * gap) / 5.25
    local dist = 1.7320508 * hexR + gap
    local cx, cy = gx + gs * 0.5, gy + gs * 0.5
    st.hexX[1], st.hexY[1] = cx, cy
    for i = 1, 6 do
        st.hexX[i + 1] = cx + RING_DX[i] * dist
        st.hexY[i + 1] = cy + RING_DY[i] * dist
    end
    return cx, cy, hexR, dist
end

local function IsMatchedHex(idx, ln, hitN)
    if not ln then return false end
    for k = 1, hitN do
        if ln[k] == idx then return true end
    end
    return false
end

-- 金库宝箱符号（第 7 号：出现即点亮 1 颗晶核）
function JackpotPanel.DrawChest(nvg, cx, cy, r, glow)
    local w, h = r * 1.55, r * 1.15
    local x0, y0 = cx - w * 0.5, cy - h * 0.38
    if glow and glow > 0 then
        SetAdditive(nvg, true)
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, r * 1.6)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.3, r * 1.6, Col(C.gold, floor(150 * glow)), Col(C.gold, 0)))
        nvgFill(nvg)
        SetAdditive(nvg, false)
    end
    if HasSprite("slot_sym_7") then
        local s = r * 2.3
        if Art.DrawSprite(nvg, "slot_sym_7", cx - s * 0.5, cy - s * 0.5, s, s, 1.0) then return end
    end
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x0, y0, w, h * 0.72, r * 0.16)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, y0, 0, y0 + h * 0.72, Col(CHEST_BODY_TOP, 255), Col(CHEST_BODY_BOT, 255)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x0 - r * 0.06, y0 - h * 0.30, w + r * 0.12, h * 0.36, r * 0.22)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, y0 - h * 0.30, 0, y0 + h * 0.06, Col(CHEST_LID_TOP, 255), Col(GOLD_DEEP, 255)))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRect(nvg, x0 + w * 0.42, y0 - h * 0.30, w * 0.16, h * 1.02)
    nvgFillColor(nvg, Col(C.gold, 255))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x0, y0, w, h * 0.72, r * 0.16)
    nvgStrokeColor(nvg, Col(INK, 220))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)
    nvgFontSize(nvg, r * 0.78)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    OutlinedText(nvg, cx, y0 + h * 0.36, "宝", C.white, 255, 1.0)
end

-- ----------------------------------------------------------------------------
-- 左区：六角蜂巢共振核（常规过门充能态）
-- ----------------------------------------------------------------------------
local function DrawHexReactor(st, nvg, run, gx, gy, gs, u, k, t, dt, font, drawSym)
    local cx, cy, hexR, dist = ComputeHexLayout(st, gx, gy, gs, u, k)
    local spin = run.slotSpinning == true
    local ratio = spin and Clamp((run.slotSpinT or 0) / max(0.01, run.slotSpinDur or 0.85), 0, 1) or 1
    local lockTbl = (run.slotLockAt ~= nil) and HEX_LOCK_REACH or HEX_LOCK_NORMAL
    local grid = (spin and run.slotPending and run.slotPending.grid) or run.slotGrid
    local reachCore = spin and (run.slotLockAt ~= nil) and ratio >= 0.43 and ratio < 0.96

    -- 圆形能量约束环 + 6 道放射导能槽
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, dist + hexR * 1.03)
    nvgFillColor(nvg, Col(WELL, 235))
    nvgFill(nvg)
    nvgStrokeColor(nvg, Col(reachCore and C.gold or HEX_RIM, reachCore and 230 or 110))
    nvgStrokeWidth(nvg, reachCore and (2.0 * u) or (1.2 * u))
    nvgStroke(nvg)

    for i = 2, 7 do
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx, cy)
        nvgLineTo(nvg, st.hexX[i], st.hexY[i])
        nvgStrokeColor(nvg, Col(CONDUIT_DIM, 110))
        nvgStrokeWidth(nvg, 1.6 * u)
        nvgStroke(nvg)
    end

    -- 结算高亮判定
    local wl = (not spin) and run.slotWinLine
    local ln = wl and LINES[wl]
    local reels = run.slotReels or NO_REELS
    local isTriple = (reels[1] ~= nil and reels[1] == reels[2] and reels[2] == reels[3])
    local hitN = isTriple and 3 or 2
    local sCfg = Config.SLOT_SYMBOLS[reels[1] or 1]
    local prizeCol = isTriple and ((sCfg and sCfg.col) or C.gold) or C.cyan
    local flash = (run.slotFlashT or 0) > 0 and (0.62 + 0.38 * sin(t * 18)) or 0.82
    local dimNonMatch = (ln ~= nil) and ((run.slotFlashT or 0) > 0)

    -- 如果处于共振中奖状态：先铺中心到命中外核的底层导能光束
    if ln then
        SetAdditive(nvg, true)
        for m = 2, hitN do
            local tid = ln[m]
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, cx, cy)
            nvgLineTo(nvg, st.hexX[tid], st.hexY[tid])
            nvgStrokeColor(nvg, Col(prizeCol, floor(215 * flash)))
            nvgStrokeWidth(nvg, 5.2 * u * k)
            nvgStroke(nvg)
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, cx, cy)
            nvgLineTo(nvg, st.hexX[tid], st.hexY[tid])
            nvgStrokeColor(nvg, Col(C.white, floor(235 * flash)))
            nvgStrokeWidth(nvg, 1.8 * u * k)
            nvgStroke(nvg)
        end
        SetAdditive(nvg, false)
    end

    -- 逐格更新锁止回弹并绘制 7 颗六角晶槽（外圈 2..7 先画，中心主核 1 压顶）
    for oi = 1, 7 do
        local idx = HEX_DRAW_ORDER[oi]
        local locked = (not spin) or (ratio >= (lockTbl[idx] or 0.5))
        if locked and not st.hexLock[idx] then st.hexPop[idx] = 1 end
        st.hexLock[idx] = locked
        local pop = st.hexPop[idx] or 0
        if pop > 0 then st.hexPop[idx] = max(0, pop - dt * 4.5) end

        local hx, hy = st.hexX[idx], st.hexY[idx]
        local isCore = (idx == 1)
        local matched = (ln ~= nil) and IsMatchedHex(idx, ln, hitN)
        local rDraw = hexR * (1 + sin(pop * pi) * 0.14) * (isCore and 1.05 or 1.0)
        local symR = rDraw * 0.56

        if matched then
            SetAdditive(nvg, true)
            nvgBeginPath(nvg)
            nvgCircle(nvg, hx, hy, rDraw * 1.28)
            nvgFillPaint(nvg, nvgRadialGradient(nvg, hx, hy, rDraw * 0.2, rDraw * 1.28, Col(prizeCol, floor(145 * flash)), Col(prizeCol, 0)))
            nvgFill(nvg)
            SetAdditive(nvg, false)
        end

        HexPath(nvg, hx, hy, rDraw)
        if matched then
            nvgFillPaint(nvg, nvgLinearGradient(nvg, hx, hy - rDraw, hx, hy + rDraw, Col(isCore and HEX_CORE_TOP or HEX_BG_TOP, 255), Col(prizeCol, 90)))
        elseif isCore then
            nvgFillPaint(nvg, nvgLinearGradient(nvg, hx, hy - rDraw, hx, hy + rDraw, Col(HEX_CORE_TOP, 255), Col(HEX_CORE_BOT, 255)))
        else
            nvgFillPaint(nvg, nvgLinearGradient(nvg, hx, hy - rDraw, hx, hy + rDraw, Col(HEX_BG_TOP, 255), Col(HEX_BG_BOT, 255)))
        end
        nvgFill(nvg)

        if locked then
            local sym = (grid and grid[idx]) or 1
            if sym == JP_SYM then
                JackpotPanel.DrawChest(nvg, hx, hy, symR, (not spin) and (0.45 + 0.55 * sin(t * 6)) or 0)
            else
                drawSym(nvg, sym, hx, hy, symR, font)
            end
        else
            local speed = (reachCore and isCore) and 14 or 16
            local sym = (floor(t * speed + idx * 1.73) % 6) + 1
            drawSym(nvg, sym, hx, hy, symR * 0.88, font)
            -- 旋转等离子扫描弧（非滚轮，纯充能观感）
            SetAdditive(nvg, true)
            local a0 = t * (isCore and 9.5 or 7.0) + idx * 1.05
            local arcCol = (reachCore and isCore) and (((floor(t * 10) % 2 == 0) and C.gold) or C.magenta) or C.cyan
            nvgBeginPath(nvg)
            nvgArc(nvg, hx, hy, rDraw * 0.72, a0, a0 + pi * 1.15, NVG_CW)
            nvgStrokeColor(nvg, Col(arcCol, 225))
            nvgStrokeWidth(nvg, 2.0 * u * k)
            nvgStroke(nvg)
            SetAdditive(nvg, false)
        end

        if dimNonMatch and not matched then
            HexPath(nvg, hx, hy, rDraw)
            nvgFillColor(nvg, Col(INK, 95))
            nvgFill(nvg)
        end

        -- 六边形外框描边
        HexPath(nvg, hx, hy, rDraw)
        if matched then
            nvgStrokeColor(nvg, Col(isTriple and C.white or prizeCol, floor(255 * flash)))
            nvgStrokeWidth(nvg, 2.4 * u * k)
        elseif reachCore and isCore then
            local rc = (floor(t * 10) % 2 == 0) and C.gold or C.magenta
            nvgStrokeColor(nvg, Col(rc, 255))
            nvgStrokeWidth(nvg, 2.6 * u * k)
        elseif isCore then
            nvgStrokeColor(nvg, Col(HEX_CORE_RIM, 225))
            nvgStrokeWidth(nvg, 2.0 * u * k)
        else
            nvgStrokeColor(nvg, Col(HEX_RIM, 175))
            nvgStrokeWidth(nvg, 1.3 * u * k)
        end
        nvgStroke(nvg)
    end

    -- 在桥接中点加一颗沿着导能路径流动的高光微粒（不遮挡图标中心）
    if ln then
        SetAdditive(nvg, true)
        local phase = (t * 2.4) % 1
        local frac = 0.32 + phase * 0.36
        for m = 2, hitN do
            local tid = ln[m]
            local pxm = cx + (st.hexX[tid] - cx) * frac
            local pym = cy + (st.hexY[tid] - cy) * frac
            nvgBeginPath(nvg)
            nvgCircle(nvg, pxm, pym, 3.2 * u * k)
            nvgFillColor(nvg, Col(C.white, floor(240 * flash)))
            nvgFill(nvg)
        end
        SetAdditive(nvg, false)
    end
end

-- ----------------------------------------------------------------------------
-- 左区：炉芯逐级充能攀升（集满 7 晶核爆发态：惊喜 → 黄金 → 超级 / 升阶）
-- ----------------------------------------------------------------------------
local function ComputeSurgeLevel(ph, jpT, res, t)
    local target = (res == "mini" and 0.36) or (res == "major" and 0.70) or 1.0
    if ph == "intro" then
        return 0.16 + 0.12 * sin(t * 10)
    elseif ph == "spin" then
        local p = Clamp((jpT or 0) / max(0.1, JP.SPIN_SEC), 0, 1)
        if res == "mini" then
            if p < 0.62 then return 0.48 * (p / 0.62) end
            return 0.48 - 0.12 * ((p - 0.62) / 0.38)
        elseif res == "major" then
            if p < 0.70 then return 0.80 * (p / 0.70) end
            return 0.80 - 0.10 * ((p - 0.70) / 0.30)
        elseif res == "next" then
            return 1 - (1 - p) ^ 2.6
        else
            return 1 - (1 - p) ^ 2.2
        end
    end
    return target
end

local function DrawCoreSurge(st, nvg, run, gx, gy, gs, u, k, t, dt, font, drawSym)
    local cx, cy, hexR, dist = ComputeHexLayout(st, gx, gy, gs, u, k)
    local ph = run.jpPhase
    local res = run.jpResult or "mini"
    local surge = ComputeSurgeLevel(ph, run.jpT, res, t)
    local isResult = (ph == "result" or ph == "release")
    local blink = (floor(t * 12) % 2 == 0)
    local isNextDone = isResult and res == "next"
    local activeStage = (surge >= 0.84) and 3 or ((surge >= 0.48) and 2 or 1)
    local tierCfg = JP.TIERS[res] or JP.TIERS.mini

    -- 约束外环 + 逐级攀升双翼导管
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, dist + hexR * 1.04)
    nvgFillColor(nvg, Col(WELL, 245))
    nvgFill(nvg)
    nvgStrokeColor(nvg, Col(isNextDone and C.green or Rainbow(t * 5), 220))
    nvgStrokeWidth(nvg, 1.8 * u)
    nvgStroke(nvg)

    for i = 1, #SURGE_CONDUITS do
        local seg = SURGE_CONDUITS[i]
        local aIdx, bIdx, th = seg[1], seg[2], seg[3]
        local lit = (surge >= th)
        local cCol = isNextDone and C.green or ((th >= 0.8) and C.gold or ((th >= 0.4) and C.magenta or C.cyan))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, st.hexX[aIdx], st.hexY[aIdx])
        nvgLineTo(nvg, st.hexX[bIdx], st.hexY[bIdx])
        nvgStrokeColor(nvg, Col(lit and cCol or CONDUIT_DIM, lit and 235 or 95))
        nvgStrokeWidth(nvg, lit and (3.2 * u * k) or (1.5 * u * k))
        nvgStroke(nvg)
    end

    -- 绘制外圈 6 格攀升梯（5=惊喜底座 / 6,4=下翼蓄能 / 7,3=黄金双核 / 2=超级冠顶）
    nvgFontFace(nvg, font or "sans")
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    for i = 1, #SURGE_CELLS do
        local sc = SURGE_CELLS[i]
        local idx, stage = sc.idx, sc.stage
        local hx, hy = st.hexX[idx], st.hexY[idx]
        local stageCol = (stage == 3 and C.gold) or (stage == 2 and C.magenta) or C.cyan
        local cellCol = isNextDone and C.green or stageCol
        local isLit = isNextDone or ((ph ~= "intro") and (stage <= activeStage)) or (ph == "intro" and stage == 1 and blink)
        local isWinnerTier = isResult and not isNextDone and (
            (res == "grand" and stage == 3) or
            (res == "major" and stage == 2) or
            (res == "mini" and stage == 1)
        )

        if isLit then
            SetAdditive(nvg, true)
            nvgBeginPath(nvg)
            nvgCircle(nvg, hx, hy, hexR * (isWinnerTier and 1.32 or 1.15))
            nvgFillPaint(nvg, nvgRadialGradient(nvg, hx, hy, hexR * 0.2, hexR * 1.3, Col(cellCol, isWinnerTier and 160 or 85), Col(cellCol, 0)))
            nvgFill(nvg)
            SetAdditive(nvg, false)
        end

        HexPath(nvg, hx, hy, hexR)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, hx, hy - hexR, hx, hy + hexR, Col(isLit and HEX_CORE_TOP or HEX_BG_TOP, 255), Col(isLit and cellCol or HEX_BG_BOT, isLit and 85 or 255)))
        nvgFill(nvg)

        if sc.label then
            local symR = hexR * 0.44
            local sy = hy - hexR * 0.14
            if sc.sym == JP_SYM then
                JackpotPanel.DrawChest(nvg, hx, sy, symR, isLit and 0.6 or 0)
            else
                drawSym(nvg, sc.sym, hx, sy, symR, font)
            end
            nvgFontSize(nvg, max(8.5, hexR * 0.42))
            OutlinedText(nvg, hx, hy + hexR * 0.42, sc.label, isLit and C.white or cellCol, isLit and 255 or 170, 1.2)
        else
            drawSym(nvg, sc.sym, hx, hy, hexR * 0.50, font)
        end

        if not isLit then
            HexPath(nvg, hx, hy, hexR)
            nvgFillColor(nvg, Col(INK, 125))
            nvgFill(nvg)
        end

        HexPath(nvg, hx, hy, hexR)
        if isWinnerTier and (blink or ph == "release") then
            nvgStrokeColor(nvg, Col(C.white, 255))
            nvgStrokeWidth(nvg, 2.4 * u * k)
        elseif isLit then
            nvgStrokeColor(nvg, Col(cellCol, 240))
            nvgStrokeWidth(nvg, 1.9 * u * k)
        else
            nvgStrokeColor(nvg, Col(HEX_RIM, 120))
            nvgStrokeWidth(nvg, 1.1 * u * k)
        end
        nvgStroke(nvg)
    end

    -- 中心主核：实时超频倍数 + 等离子充能进度环
    local coreR = hexR * 1.10
    local arcCol = isNextDone and C.green or (isResult and tierCfg.col or Rainbow(t * 4))
    HexPath(nvg, cx, cy, coreR)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - coreR, cx, cy + coreR, Col(HEX_CORE_TOP, 255), Col(INK, 255)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, Col(arcCol, 255))
    nvgStrokeWidth(nvg, 2.2 * u * k)
    nvgStroke(nvg)

    SetAdditive(nvg, true)
    nvgBeginPath(nvg)
    nvgArc(nvg, cx, cy, coreR * 0.80, -pi * 0.5, -pi * 0.5 + max(0.05, surge) * pi * 2, NVG_CW)
    nvgStrokeColor(nvg, Col(arcCol, 245))
    nvgStrokeWidth(nvg, 2.6 * u * k)
    nvgStroke(nvg)
    SetAdditive(nvg, false)

    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFontSize(nvg, max(8.5, coreR * 0.36))
    nvgFillColor(nvg, Col(isNextDone and C.green or C.white, 235))
    nvgText(nvg, cx, cy - coreR * 0.28, isNextDone and "升阶!" or "超频")
    nvgFontSize(nvg, max(12, coreR * 0.62))
    local showBonus = isNextDone and ((run.jpBonus or 1) + 1) or (run.jpBonus or 1)
    OutlinedText(nvg, cx, cy + coreR * 0.22, "×" .. tostring(showBonus), isNextDone and C.green or C.gold, 255, 1.4)
end

-- ----------------------------------------------------------------------------
-- 面板主体（斜切科技能量舱；返回六角蜂巢中心作为飞行令牌锚点）
-- ----------------------------------------------------------------------------
function JackpotPanel.Draw(st, nvg, run, l, topY, u, t, dt, font, drawSym)
    local avail = (l.y + l.h - 6) - topY
    local ph = max(100 * u, min(150 * u, avail))
    local py = min(topY, l.y + l.h - ph - 6)
    local pw = min(l.w - 12, 376 * u)
    local px = l.x + (l.w - pw) * 0.5
    local k = ph / (150 * u)
    st.rect.x, st.rect.y, st.rect.w, st.rect.h = px, py, pw, ph
    local jpOn = run.jpPhase ~= nil
    local lamps = run.jpLamps or 0
    local nearFull = (not jpOn) and lamps >= JP.LAMPS - 1

    -- 外框：斜切赛博能量舱（彻底告别圆角彩灯跑马边框）
    local ch = 11 * u
    local border = jpOn and Rainbow(t * 5) or (nearFull and ((floor(t * 6) % 2 == 0) and C.gold or C.magenta) or C.cyan)
    SetAdditive(nvg, true)
    nvgBeginPath(nvg)
    nvgRect(nvg, px - 14, py - 14, pw + 28, ph + 28)
    nvgFillPaint(nvg, nvgBoxGradient(nvg, px, py, pw, ph, ch, 20 * u, Col(border, jpOn and 155 or 55), Col(border, 0)))
    nvgFill(nvg)
    SetAdditive(nvg, false)

    ChamferRectPath(nvg, px, py, pw, ph, ch)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, py, 0, py + ph, Col(PANEL_TOP, 246), Col(PANEL_BOT, 250)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, Col(border, jpOn and 255 or 215))
    nvgStrokeWidth(nvg, 2.0 * u)
    nvgStroke(nvg)

    -- 顶部能量导流饰条 + 四角机甲角标
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, px + ch + 10 * u, py + 2 * u)
    nvgLineTo(nvg, px + pw - ch - 10 * u, py + 2 * u)
    nvgStrokeColor(nvg, Col(jpOn and Rainbow(t * 6) or C.gold, 150))
    nvgStrokeWidth(nvg, 1.5 * u)
    nvgStroke(nvg)

    -- 左：7 格六角蜂巢共振核 / 炉芯逐级攀升态
    local pad = 9 * u * k
    local gs = ph - pad * 2
    local gx, gy = px + pad, py + pad
    if jpOn then
        DrawCoreSurge(st, nvg, run, gx, gy, gs, u, k, t, dt, font, drawSym)
    else
        DrawHexReactor(st, nvg, run, gx, gy, gs, u, k, t, dt, font, drawSym)
    end

    -- 右：金库宝池信息
    local rx = gx + gs + 12 * u
    local rw = px + pw - pad - rx
    nvgFontFace(nvg, font or "sans")

    -- (1) 标题 + 状态
    local spin = run.slotSpinning == true
    local q = run.slotQueue or 0
    local sideKey = (jpOn and ("jp" .. tostring(run.jpPhase)) or ((spin and "s" or "i") .. q)) .. (nearFull and "n" or "")
    if sideKey ~= st.sideKey then
        st.sideKey = sideKey
        if jpOn then
            st.sideTxt = "炉芯超频!"
        elseif spin then
            st.sideTxt = (run.slotLockAt ~= nil) and "蓄能冲刺!!" or "共振充能"
        elseif q > 0 then
            st.sideTxt = "待充+" .. tostring(q)
        else
            st.sideTxt = "过门启共振"
        end
    end
    local innerH = ph - pad * 2
    local ty0 = py + pad + 8 * u * k
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFontSize(nvg, 13 * u * k)
    OutlinedText(nvg, rx, ty0, "金库宝池 · 超级", C.gold, 255, 1.2)
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFontSize(nvg, 11.5 * u * k)
    local sCol = (jpOn or (spin and run.slotLockAt ~= nil)) and ((floor(t * 8) % 2 == 0) and C.gold or C.magenta) or C.muted
    OutlinedText(nvg, rx + rw, ty0, st.sideTxt, sCol, 255, 1.1)

    -- (2) 超级金库大数字（与黄金/惊喜同口径取含保底可领额；养分飘字仍统计裸池注入）
    local rawPool = run.jpPool or 0
    local displayGrand = (run.GetJpTierAmount and run:GetJpTierAmount("grand")) or rawPool
    local shown = st.shownPool
    if displayGrand < shown * 0.5 or shown <= 0 then
        shown = displayGrand
    else
        shown = shown + (displayGrand - shown) * min(1, dt * 4)
    end
    st.shownPool = shown
    local grow = rawPool - (st.lastPool or rawPool)
    st.lastPool = rawPool
    if grow > 0 then st.feedAcc = st.feedAcc + grow end
    local key = floor(shown / max(1, 10 ^ max(0, floor(math.log(max(shown, 1), 10)) - 3)))
    if key ~= st.poolKey then
        st.poolKey = key
        st.poolTxt = Money(shown)
    end
    local amtY = py + pad + innerH * 0.33
    local pulse = min(1, st.feedT > 0 and st.feedT * 3 or 0)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local fs = 30 * u * k * (1 + pulse * 0.06)
    local tw = EstTextW(st.poolTxt, fs)
    if tw > rw then fs = fs * rw / tw end
    nvgFontSize(nvg, fs)
    OutlinedText(nvg, rx, amtY, st.poolTxt, jpOn and Rainbow(t * 4) or C.gold, 255, 2.2)

    -- 养分飘字：每 0.9 秒汇总一次注入量
    st.feedT = max(0, (st.feedT or 0) - dt)
    st.feedClock = (st.feedClock or 0) + dt
    if st.feedClock >= 0.9 then
        st.feedClock = 0
        if st.feedAcc > 0 and not jpOn then
            local pops = st.feedPops
            if #pops < 4 then
                pops[#pops + 1] = { age = 0, txt = "+" .. Money(st.feedAcc) }
            end
            st.feedT = 0.35
        end
        st.feedAcc = 0
    end
    local pops = st.feedPops
    local i = 1
    while i <= #pops do
        local p = pops[i]
        p.age = p.age + dt
        if p.age >= 1.1 then
            table.remove(pops, i)
        else
            local a = (p.age < 0.8) and 1 or (1 - (p.age - 0.8) / 0.3)
            nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
            nvgFontSize(nvg, 10.5 * u * k)
            OutlinedText(nvg, rx + rw, amtY - 13 * u * k - p.age * 14 * u, p.txt, C.green, floor(230 * a), 1.0)
            i = i + 1
        end
    end

    -- (3) 黄金 / 惊喜档位预估
    local tierKey = floor(math.log(max(1, run:GetJpTierAmount("major")), 10) * 300) * 1000
        + floor(math.log(max(1, run:GetJpTierAmount("mini")), 10) * 300)
    if tierKey ~= st.tierKey then
        st.tierKey = tierKey
        st.tierTxt = "黄金 " .. Money(run:GetJpTierAmount("major")) .. "  惊喜 " .. Money(run:GetJpTierAmount("mini"))
    end
    local tierY = py + pad + innerH * 0.53
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local tfs = 11 * u * k
    local ttw = EstTextW(st.tierTxt, tfs)
    if ttw > rw then tfs = tfs * rw / ttw end
    nvgFontSize(nvg, tfs)
    nvgFillColor(nvg, Col(C.white, 200))
    nvgText(nvg, rx, tierY, st.tierTxt)

    -- (4) 7 颗六角晶核充能条
    if lamps > (st.lastLamps or 0) then
        for li = (st.lastLamps or 0) + 1, min(JP.LAMPS, lamps) do st.lampFlash[li] = 1 end
    end
    st.lastLamps = lamps
    local lampY = py + ph - pad - 11 * u * k
    local lampR = min(9.5 * u * k, (rw - 4 * u) / (JP.LAMPS * 2.5))
    local lampGap = (rw - lampR * 2) / (JP.LAMPS - 1)
    for li = 1, JP.LAMPS do
        local lx = rx + lampR + (li - 1) * lampGap
        local on = jpOn or li <= lamps
        local fl = st.lampFlash[li] or 0
        if fl > 0 then st.lampFlash[li] = max(0, fl - dt * 1.6) end
        local lc = jpOn and Rainbow(t * 6 + li) or C.gold
        local cr = lampR * (1 + fl * 0.28)
        if on then
            SetAdditive(nvg, true)
            nvgBeginPath(nvg)
            nvgCircle(nvg, lx, lampY, lampR * (1.9 + fl * 1.3))
            nvgFillPaint(nvg, nvgRadialGradient(nvg, lx, lampY, lampR * 0.3, lampR * (1.9 + fl * 1.3), Col(lc, floor(145 + fl * 95)), Col(lc, 0)))
            nvgFill(nvg)
            SetAdditive(nvg, false)
        end
        HexPath(nvg, lx, lampY, cr)
        if on then
            nvgFillPaint(nvg, nvgRadialGradient(nvg, lx - cr * 0.25, lampY - cr * 0.25, 0, cr * 1.2, Col(C.white, 255), Col(lc, 255)))
        else
            local blinkNext = nearFull and li == lamps + 1 and (floor(t * 6) % 2 == 0)
            nvgFillColor(nvg, Col(blinkNext and LAMP_NEXT or LAMP_OFF, 255))
        end
        nvgFill(nvg)
        nvgStrokeColor(nvg, Col(on and C.white or LAMP_RIM_OFF, 210))
        nvgStrokeWidth(nvg, 1.1)
        nvgStroke(nvg)
    end

    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local hintKey = jpOn and -1 or lamps
    if hintKey ~= st.hintKey then
        st.hintKey = hintKey
        if jpOn then
            st.hintTxt = "炉芯满载 · 逐级冲阶中"
        elseif nearFull then
            st.hintTxt = "差 1 颗晶核启动炉芯超频!!"
        else
            st.hintTxt = string.format("宝箱充能 %d/%d · 集满启动炉芯超频", lamps, JP.LAMPS)
        end
    end
    local hfs = 10 * u * k
    local htw = EstTextW(st.hintTxt, hfs)
    if htw > rw then hfs = hfs * rw / htw end
    nvgFontSize(nvg, hfs)
    nvgFillColor(nvg, Col(nearFull and C.gold or C.muted, 255))
    nvgText(nvg, rx, py + pad + innerH * 0.72, st.hintTxt)

    return gx + gs * 0.5, gy + gs * 0.5
end

-- ----------------------------------------------------------------------------
-- 全屏层：炉芯超频横幅 / 超频升阶 / 倾泻巨额数字
-- ----------------------------------------------------------------------------
function JackpotPanel.DrawOverlay(st, nvg, run, l, u, t, dt, font)
    local ph = run.jpPhase
    if not ph then
        st.relShown = 0
        return
    end
    local cx = l.x + l.w * 0.5
    local cy = l.y + l.h * 0.40
    nvgFontFace(nvg, font or "sans")
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    if ph == "intro" or ph == "spin" or ph == "result" then
        local dim = (ph == "intro") and min(1, (run.jpT or 0) * 3) or 1
        local rc = st.rect
        nvgBeginPath(nvg)
        nvgRect(nvg, l.x, l.y, l.w, max(0, rc.y - 8 - l.y))
        nvgRect(nvg, l.x, rc.y + rc.h + 8, l.w, max(0, l.y + l.h - rc.y - rc.h - 8))
        nvgFillColor(nvg, Col(INK, floor(130 * dim)))
        nvgFill(nvg)
        local bx = cx
        local by = l.y + l.h * ((ph == "intro") and 0.40 or 0.30)
        local pop = (ph == "intro") and (1 + max(0, 0.35 - (run.jpT or 0)) * 2.2) or 1
        local bw, bh = min(l.w - 20, 320 * u) * pop, 70 * u * pop
        SetAdditive(nvg, true)
        nvgBeginPath(nvg)
        nvgEllipse(nvg, bx, by, bw * 0.75, bh * 1.2)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, bx, by, bh * 0.2, bw * 0.75, Col(Rainbow(t * 3), 120), Col(C.gold, 0)))
        nvgFill(nvg)
        SetAdditive(nvg, false)
        ChamferRectPath(nvg, bx - bw * 0.5, by - bh * 0.5, bw, bh, 12 * u)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, by - bh * 0.5, 0, by + bh * 0.5, Col(PANEL_TOP, 240), Col(PANEL_BOT, 245)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, Col(Rainbow(t * 5), 255))
        nvgStrokeWidth(nvg, 3 * u)
        nvgStroke(nvg)
        nvgFontSize(nvg, 34 * u * pop)
        OutlinedText(nvg, bx, by - 8 * u * pop, "炉芯超频!!", C.gold, 255, 2.4)
        local key = tostring(run.jpRound or 1) .. ":" .. tostring(run.jpBonus or 1) .. ":" .. ph .. ":" .. tostring(run.jpResult)
        if key ~= st.bannerKey then
            st.bannerKey = key
            if ph == "result" and run.jpResult == "next" then
                st.bannerTxt = "超频升阶!! 宝库倍数升至 ×" .. tostring((run.jpBonus or 1) + 1)
            elseif ph == "result" then
                local tier = JP.TIERS[run.jpResult or "mini"]
                st.bannerTxt = (tier and tier.name or "金库宝藏") .. " 达成!!"
            elseif (run.jpRound or 1) > 1 then
                st.bannerTxt = string.format("超频第 %d 阶 · 倍数 ×%d · 冲击超级金库!", run.jpRound, run.jpBonus or 1)
            else
                local grandAmt = (run.GetJpTierAmount and run:GetJpTierAmount("grand")) or run.jpPool
                st.bannerTxt = "超级金库 " .. Money(grandAmt) .. " 逐级冲阶释放"
            end
        end
        nvgFontSize(nvg, 14 * u * pop)
        local subCol = (ph == "result") and (JP.TIERS[run.jpResult or "mini"] or JP.TIERS.mini).col or C.white
        OutlinedText(nvg, bx, by + 20 * u * pop, st.bannerTxt, subCol, 255, 1.4)
        return
    end

    -- 倾泻：屏幕中央巨额数字从 0 滚到派奖额
    local pay = run.jpPayout
    if not pay then return end
    local tt = run.jpT or 0
    local x = min(1, tt / 1.6)
    local e = 1 - (1 - x) ^ 3
    local val = (pay.amount or 0) * e
    local rk = floor(val / max(1, (pay.amount or 1) / 400))
    if rk ~= st.relKey then
        st.relKey = rk
        st.relTxt = "+" .. Money(val)
    end
    local tierCol = pay.col or C.gold
    local fade = (tt > JP.RELEASE_SEC - 0.5) and max(0, (JP.RELEASE_SEC - tt) / 0.5) or 1
    SetAdditive(nvg, true)
    local rays = 14
    local rr = min(l.w, l.h) * 0.62
    for i = 0, rays - 1 do
        local a0 = t * 0.8 + i * (2 * pi / rays)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx, cy)
        nvgLineTo(nvg, cx + cos(a0) * rr, cy + sin(a0) * rr)
        nvgLineTo(nvg, cx + cos(a0 + 0.13) * rr, cy + sin(a0 + 0.13) * rr)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, 10, rr, Col(tierCol, floor(110 * fade)), Col(tierCol, 0)))
        nvgFill(nvg)
    end
    SetAdditive(nvg, false)
    local pop = 1 + max(0, 0.3 - tt) * 2.5
    nvgFontSize(nvg, 40 * u * pop)
    OutlinedText(nvg, cx, cy - 34 * u, (pay.name or "金库宝藏") .. "!!", tierCol, floor(255 * fade), 2.8)
    if (pay.bonus or 1) > 1 then
        nvgFontSize(nvg, 18 * u)
        OutlinedText(nvg, cx, cy - 2 * u, "升阶倍数 ×" .. tostring(pay.bonus), C.green, floor(255 * fade), 1.6)
    end
    local fs = 44 * u
    local tw = EstTextW(st.relTxt, fs)
    if tw > l.w - 24 then fs = fs * (l.w - 24) / tw end
    nvgFontSize(nvg, fs)
    OutlinedText(nvg, cx, cy + 34 * u, st.relTxt, (x >= 1 and floor(t * 10) % 2 == 0) and C.white or C.gold, floor(255 * fade), 3.0)
    nvgFontSize(nvg, 14 * u)
    OutlinedText(nvg, cx, cy + 66 * u, "金库开启！金币瀑布倾泻推台", C.white, floor(230 * fade), 1.2)
end

return JackpotPanel
