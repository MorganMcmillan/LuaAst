--- An error in the source being parsed, as opposed to a bug in the parser.
local ParseError = {}
ParseError.__tostring = function(self)
    return self.line .. ":" .. self.col .. ": " .. self.message
end

--- @param message string
--- @param line integer
--- @param col integer
function ParseError.new(message, line, col)
    return setmetatable({ message = message, line = line, col = col }, ParseError)
end

function ParseError.is(value)
    return getmetatable(value) == ParseError
end

return ParseError
