local MathExtension = {}

function MathExtension:Clamp(targetValue, min, max)
    assert(min < max)
    if targetValue < min then
        targetValue = min
    elseif targetValue > max then
        targetValue = max
    end
    
    return targetValue
end

return MathExtension