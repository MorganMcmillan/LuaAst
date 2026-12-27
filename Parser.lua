local ParseError = require("ParseError")

--- @class Parser: class
--- @field tokens string[] the input tokens, parsed from source code
--- @field tokenTypes TokenType[] the types of each token, parralel with the `tokens` array
--- @field pos integer the current token's position
--- @field lines integer[] the line of each token
--- @field cols integer[] the column of each token
--- @field spaced boolean[] whether each token has whitespace before it
--- @field furthest table? the ParseError that got furthest into the input
local Parser = require("class"):extend("Parser")

local descriptions = {
    ["<indent>"] = "an indented block",
    ["<dedent>"] = "the end of the block",
    ["<newline>"] = "the end of the line",
    eof = "the end of the file",
}

--- @param token string
--- @return string
function Parser.describe(token)
    return descriptions[token] or ("'" .. token .. "'")
end

function Parser:init(tokens, tokenTypes, lines, cols, spaced)
    self.tokens = tokens
    self.tokenTypes = tokenTypes
    self.lines = lines or {}
    self.cols = cols or {}
    self.spaced = spaced or {}
    self.pos = 1
end

function Parser:isEof()
    return self.tokenTypes[self.pos] == "eof"
end

--- @param offset integer? how many tokens to look ahead
function Parser:peek(offset)
    local pos = self.pos + (offset or 0)
    return self.tokens[pos], self.tokenTypes[pos]
end

--- @param offset integer?
--- @return boolean
function Parser:spacedBefore(offset)
    return self.spaced[self.pos + (offset or 0)]
end

--- The line of the current token
function Parser:line()
    return self.lines[self.pos]
end

--- Throws a ParseError at the current token.
--- @param message string
function Parser:fail(message)
    local err = ParseError.new(message, self.lines[self.pos] or 1, self.cols[self.pos] or 1)
    err.pos = self.pos
    -- At equal positions the first error is the deepest, so most specific, one
    if not self.furthest or err.pos > self.furthest.pos then
        self.furthest = err
    end
    error(err, 0)
end

--- Attempts to parse, restoring the position on failure.
--- @return boolean ok, any result
function Parser:try(parsable)
    local start = self.pos
    local ok, result = pcall(self.accept, self, parsable)
    if ok then return true, result end
    if not ParseError.is(result) then error(result, 0) end -- a bug, not bad input
    self.pos = start
    return false, result
end

function Parser:skip()
    self.pos = self.pos + 1
end

function Parser:next()
    local pos = self.pos
    local token, tokenType = self.tokens[pos], self.tokenTypes[pos]
    self.pos = pos + 1
    return token, tokenType
end

function Parser:consume(expected)
    local token = self:peek()
    if expected ~= token then
        self:fail("Expected " .. Parser.describe(expected) .. ", got " .. Parser.describe(token) .. ".")
    end
    self:skip()
    return token
end

function Parser:isNext(token)
    local currentToken = self.tokens[self.pos]
    if currentToken == token then
        self:skip()
        return true
    end
    return false
end

---Checks if the current token is as expected, without consuming it
---@param token string
---@return boolean
function Parser:check(token)
    return self.tokens[self.pos] == token
end

--- Accepts a parsable object or function
--- @generic T
--- @param parsable Parsable<T>
--- @return T
function Parser:accept(parsable)
    local t = type(parsable)
    if t == "function" then
        return parsable(self)
    elseif t == "table" then
        return parsable:parse(self)
    else
        error("Expected parsable (function or class), got " .. t .. ".")
    end
end

return Parser
