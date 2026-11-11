local AddonBrowserCenter = AddonBrowserCenter
AddonBrowserCenter.Themes = AddonBrowserCenter.Themes or {}
local Themes = AddonBrowserCenter.Themes

local function c(r, g, b, a)
    return { r, g, b, a or 1 }
end

Themes.order = {
    "Classic Obsidian",
    "Classic Emerald",
    "Classic Amethyst",
    "Classic Parchment",
    "Classic Silver",
    "Modern Midnight",
    "Modern Graphite",
    "Modern Neon",
    "Modern Cloud",
    "Modern Mint",
}

Themes.data = {
    ["Classic Obsidian"] = {
        family="Classic", tone="Dark",
        bg=c(0.055,0.045,0.035,0.97), panel=c(0.105,0.085,0.060,0.98), panel2=c(0.135,0.105,0.070,0.98),
        row=c(0.095,0.075,0.055,0.92), rowAlt=c(0.075,0.060,0.045,0.92), border=c(0.58,0.45,0.20),
        text=c(1.00,0.91,0.68), muted=c(0.70,0.65,0.55), accent=c(0.90,0.63,0.18), select=c(0.35,0.25,0.08),
        good=c(0.30,0.90,0.35), warn=c(1.00,0.72,0.20), bad=c(1.00,0.32,0.28), disabled=c(0.43,0.40,0.36),
    },
    ["Classic Emerald"] = {
        family="Classic", tone="Dark",
        bg=c(0.035,0.065,0.050,0.97), panel=c(0.055,0.105,0.075,0.98), panel2=c(0.075,0.135,0.095,0.98),
        row=c(0.050,0.095,0.070,0.92), rowAlt=c(0.040,0.078,0.058,0.92), border=c(0.28,0.62,0.38),
        text=c(0.86,0.98,0.87), muted=c(0.60,0.76,0.65), accent=c(0.35,0.82,0.48), select=c(0.10,0.35,0.18),
        good=c(0.35,0.95,0.45), warn=c(1.00,0.75,0.25), bad=c(1.00,0.35,0.30), disabled=c(0.38,0.50,0.42),
    },
    ["Classic Amethyst"] = {
        family="Classic", tone="Dark",
        bg=c(0.060,0.040,0.075,0.97), panel=c(0.100,0.060,0.125,0.98), panel2=c(0.130,0.080,0.160,0.98),
        row=c(0.095,0.060,0.115,0.92), rowAlt=c(0.075,0.050,0.095,0.92), border=c(0.60,0.38,0.72),
        text=c(0.96,0.88,1.00), muted=c(0.72,0.63,0.78), accent=c(0.72,0.45,0.90), select=c(0.28,0.12,0.38),
        good=c(0.40,0.92,0.50), warn=c(1.00,0.74,0.25), bad=c(1.00,0.34,0.34), disabled=c(0.48,0.40,0.52),
    },
    ["Classic Parchment"] = {
        family="Classic", tone="Light",
        bg=c(0.46,0.39,0.29,0.98), panel=c(0.72,0.64,0.49,0.99), panel2=c(0.84,0.77,0.61,0.99),
        row=c(0.80,0.73,0.58,0.98), rowAlt=c(0.73,0.65,0.50,0.98), border=c(0.25,0.16,0.07),
        text=c(0.10,0.065,0.035), muted=c(0.30,0.24,0.16), accent=c(0.50,0.24,0.045), select=c(0.66,0.49,0.22),
        good=c(0.04,0.34,0.08), warn=c(0.54,0.29,0.01), bad=c(0.60,0.055,0.045), disabled=c(0.42,0.38,0.31),
    },
    ["Classic Silver"] = {
        family="Classic", tone="Light",
        bg=c(0.42,0.44,0.47,0.98), panel=c(0.68,0.70,0.73,0.99), panel2=c(0.80,0.82,0.84,0.99),
        row=c(0.76,0.78,0.80,0.98), rowAlt=c(0.69,0.71,0.74,0.98), border=c(0.20,0.22,0.26),
        text=c(0.055,0.060,0.070), muted=c(0.26,0.28,0.31), accent=c(0.13,0.30,0.52), select=c(0.48,0.61,0.75),
        good=c(0.03,0.34,0.09), warn=c(0.56,0.31,0.02), bad=c(0.62,0.055,0.06), disabled=c(0.41,0.43,0.46),
    },
    ["Modern Midnight"] = {
        family="Modern", tone="Dark",
        bg=c(0.025,0.035,0.055,0.98), panel=c(0.045,0.060,0.085,0.99), panel2=c(0.060,0.080,0.110,0.99),
        row=c(0.050,0.070,0.095,0.94), rowAlt=c(0.038,0.055,0.078,0.94), border=c(0.18,0.34,0.50),
        text=c(0.88,0.94,1.00), muted=c(0.55,0.65,0.76), accent=c(0.20,0.62,0.95), select=c(0.08,0.28,0.48),
        good=c(0.24,0.86,0.45), warn=c(1.00,0.69,0.20), bad=c(1.00,0.30,0.32), disabled=c(0.36,0.44,0.52),
    },
    ["Modern Graphite"] = {
        family="Modern", tone="Dark",
        bg=c(0.045,0.047,0.052,0.98), panel=c(0.075,0.078,0.085,0.99), panel2=c(0.105,0.108,0.115,0.99),
        row=c(0.085,0.088,0.095,0.94), rowAlt=c(0.065,0.068,0.075,0.94), border=c(0.34,0.36,0.40),
        text=c(0.94,0.95,0.96), muted=c(0.64,0.66,0.69), accent=c(0.62,0.70,0.80), select=c(0.22,0.26,0.32),
        good=c(0.30,0.88,0.45), warn=c(1.00,0.70,0.22), bad=c(1.00,0.32,0.32), disabled=c(0.42,0.44,0.47),
    },
    ["Modern Neon"] = {
        family="Modern", tone="Dark",
        bg=c(0.015,0.020,0.025,0.99), panel=c(0.025,0.035,0.042,0.99), panel2=c(0.035,0.050,0.058,0.99),
        row=c(0.028,0.042,0.048,0.95), rowAlt=c(0.020,0.032,0.038,0.95), border=c(0.00,0.65,0.72),
        text=c(0.88,1.00,0.98), muted=c(0.46,0.72,0.72), accent=c(0.00,0.92,0.86), select=c(0.00,0.28,0.30),
        good=c(0.15,1.00,0.52), warn=c(1.00,0.75,0.12), bad=c(1.00,0.22,0.42), disabled=c(0.30,0.48,0.48),
    },
    ["Modern Cloud"] = {
        family="Modern", tone="Light",
        bg=c(0.64,0.68,0.72,0.99), panel=c(0.84,0.87,0.90,0.99), panel2=c(0.93,0.95,0.97,0.99),
        row=c(0.90,0.92,0.94,0.98), rowAlt=c(0.84,0.87,0.90,0.98), border=c(0.30,0.38,0.47),
        text=c(0.045,0.075,0.105), muted=c(0.28,0.34,0.40), accent=c(0.075,0.38,0.70), select=c(0.55,0.72,0.88),
        good=c(0.025,0.39,0.14), warn=c(0.61,0.35,0.01), bad=c(0.66,0.055,0.09), disabled=c(0.43,0.48,0.53),
    },
    ["Modern Mint"] = {
        family="Modern", tone="Light",
        bg=c(0.60,0.68,0.65,0.99), panel=c(0.83,0.89,0.86,0.99), panel2=c(0.93,0.96,0.95,0.99),
        row=c(0.89,0.93,0.91,0.98), rowAlt=c(0.82,0.88,0.85,0.98), border=c(0.24,0.43,0.36),
        text=c(0.035,0.11,0.085), muted=c(0.23,0.37,0.32), accent=c(0.025,0.47,0.33), select=c(0.48,0.70,0.61),
        good=c(0.02,0.39,0.16), warn=c(0.60,0.35,0.025), bad=c(0.66,0.055,0.07), disabled=c(0.37,0.47,0.42),
    },
}

function Themes:Get(name)
    return self.data[name] or self.data[self.order[1]]
end

function Themes:GetCurrent()
    local name = AddonBrowserCenter.DB.data.config.theme
    if not self.data[name] then
        name = self.order[1]
        AddonBrowserCenter.DB.data.config.theme = name
    end
    return self.data[name], name
end

function Themes:Next(step)
    step = step or 1
    local current = AddonBrowserCenter.DB.data.config.theme
    local index = 1
    for i, name in ipairs(self.order) do
        if name == current then index = i break end
    end
    index = index + step
    if index > #self.order then index = 1 end
    if index < 1 then index = #self.order end
    AddonBrowserCenter.DB.data.config.theme = self.order[index]
    return self.order[index]
end

function Themes:Set(name)
    if self.data[name] then
        AddonBrowserCenter.DB.data.config.theme = name
        return true
    end
    return false
end
