-- Small text helpers shared by the UI
local TextUtil = {}

-- Explanations end without a period; the ones between sentences stay
function TextUtil.TrimPeriod(text)
    return (text:gsub("%.$", ""))
end

return TextUtil
