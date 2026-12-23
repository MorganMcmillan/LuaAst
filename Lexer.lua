---@alias TokenType "number" | "string" | "char" | "identifier" | "keyword" | "punctuation" | "eof"

local sub, match = string.sub, string.match
local max = math.max

local ParseError = require("ParseError")
local charSets = require("charSets")
local whitespace = charSets.ws_nl
local ident = charSets.ident
local identStarter = charSets.identStarter
local digit = charSets.digit

--- @class Set<T>: table<T, true>
--- @alias char string
--- @alias Token string | number

-- Character sets

---@class Lexer: class
---@field input string the input source code
---@field pos integer the current input position
---@field tokens { [string]: true | fun(self): string?, TokenType? } the set of allowed tokens. Function values means that the token sequence takes control of the lexer.
---@field lookaheads { [string]: integer } the lookahead lengths for each token. These are iterated backwards to allow matching multi-character tokens.
---@field keywords Set<string>
local Lexer = require("class"):extend("Lexer")

-- Note: I may add a config table later, for things like identifiers and numbers.

--- @class LexerOptions
--- @field indent? boolean emit "<indent>", "<dedent>" and "<newline>" tokens (off inside brackets)
--- @field lineComment? string starts a comment that runs to the end of the line
--- @field blockComment? string starts and ends a multi-line comment
--- @field ppNumbers? boolean take any run that starts with a digit as a number, as a C preprocessor does

---@param tokens { [integer]: string, [string]: true | fun(self): string } the allowed tokens
---@param options? LexerOptions
function Lexer:init(tokens, options)
    self.options = options or {}
    local tokenSet = {}
    local lookaheads = {}
    local keywords = {}
    for token, v in pairs(tokens) do
        -- Conform array part to
        if type(token) == "number" then -- token is in array part
            token = v --[[@as Token]]
            v = true
        end

        local c = sub(token, 1, 1)
        if match(c, "%a") then
            keywords[token] = true
        else
            local group = lookaheads[c]
            if not group then
                lookaheads[c] = #token
            else
                lookaheads[c] = max(group, #token)
            end

            tokenSet[token] = v
        end
    end

    self.tokens = tokenSet
    self.lookaheads = lookaheads
    self.keywords = keywords
end

function Lexer:peek()
    return sub(self.input, self.pos, self.pos)
end

function Lexer:peekAhead(by)
    local pos = self.pos + by
    return sub(self.input, pos, pos)
end

function Lexer:next()
    local char = sub(self.input, self.pos, self.pos)
    self.pos = self.pos + 1
    return char
end

---Skips the current character
function Lexer:skip()
    self.pos = self.pos + 1
end

--- Takes n characters from the input, starting at the current character.
--- Does not advance the position.
--- @param n integer the number of characters to take
--- @return string
function Lexer:take(n)
    local pos = self.pos
    return sub(self.input, pos, pos + n - 1)
end

---Takes characters while they are in a set. The position is then set *after* the end of the taken characters.
---@param set { [string]: true } the set of characters
---@return string
function Lexer:takeWhile(set)
    local start = self.pos
    while set[self:peek()] do
        self:skip()
    end
    return sub(self.input, start, self.pos - 1)
end

---Takes characters while they are in a set
---@param set { [string]: true } the set of characters
---@return string
function Lexer:takeUntil(set)
    local start = self.pos
    while self.pos <= #self.input and not set[self:peek()] do
        self:skip()
    end
    return sub(self.input, start, self.pos - 1)
end

--- Throws a ParseError at the current position.
function Lexer:fail(message)
    error(ParseError.new(message, self.line, self.pos - self.lineStart + 1), 0)
end

--- Skips whitespace and comments.
--- @return boolean newline whether a new line was started
function Lexer:skipTrivia()
    local input = self.input
    local lineComment, blockComment = self.options.lineComment, self.options.blockComment
    local newline = false

    local function countLines(from, to)
        for at in input:sub(from, to):gmatch("()\n") do
            self.line = self.line + 1
            self.lineStart = from + at
            newline = true
        end
    end

    while true do
        local c = self:peek()
        if whitespace[c] then
            countLines(self.pos, self.pos)
            self:skip()
        elseif blockComment and self:take(#blockComment) == blockComment then
            local _, last = input:find(blockComment, self.pos + #blockComment, true)
            if not last then self:fail("Unterminated block comment.") end
            countLines(self.pos, last)
            self.pos = last + 1
        elseif lineComment and self:take(#lineComment) == lineComment then
            self.pos = input:find("\n", self.pos, true) or #input + 1
        else
            return newline
        end
    end
end

local opening = { ["("] = true, ["["] = true, ["{"] = true }
local closing = { [")"] = true, ["]"] = true, ["}"] = true }

--- Lexes a list of tokens.
--- This is the main function that lexes the input.
--- @param input string the input to lex
--- @return Token[] tokens, TokenType[] tokenTypes, integer[] lines, integer[] cols, boolean[] spaced
--- `spaced[i]` is true when whitespace or a comment comes before token `i`.
function Lexer:lex(input)
    self.input = input
    self.pos, self.line, self.lineStart = 1, 1, 1

    local tokens, tokenTypes, lines, cols, spaced = {}, {}, {}, {}, {}
    local n = 0
    local endLine, endCol = 1, 1 -- where the previous token ended
    local indents, depth = { "" }, 0

    local function push(token, tokenType, line, col, isSpaced)
        n = n + 1
        tokens[n], tokenTypes[n], lines[n], cols[n], spaced[n] = token, tokenType, line, col, isSpaced
    end

    -- Layout tokens are positioned after the previous token, where the error would be
    local function layout(name)
        push("<" .. name .. ">", name, endLine, endCol, true)
    end

    while true do
        local start = self.pos
        local newline = self:skipTrivia()
        local isSpaced = self.pos > start
        if self.pos > #input then break end

        if self.options.indent and depth == 0 and (newline or n == 0) then
            local indent = input:match("^[ \t]*", self.lineStart)
            local top = indents[#indents]
            if indent ~= top and indent:sub(1, #top) == top then
                indents[#indents + 1] = indent
                layout("indent")
            else
                while #indents[#indents] > #indent do
                    indents[#indents] = nil
                    layout("dedent")
                end
                if indents[#indents] ~= indent then
                    self:fail("Indentation does not match any enclosing block.")
                end
                if n > 0 then layout("newline") end
            end
        end

        local line, col = self.line, self.pos - self.lineStart + 1
        local token, tokenType = self:lexToken()
        if token ~= nil then
            push(token, tokenType, line, col, isSpaced)
            if tokenType == "punctuation" then
                if opening[token] then
                    depth = depth + 1
                elseif closing[token] and depth > 0 then
                    depth = depth - 1
                end
            end
        end
        endLine, endCol = self.line, self.pos - self.lineStart + 1
    end

    for _ = 2, depth == 0 and #indents or 1 do
        layout("dedent")
    end
    push("eof", "eof", endLine, endCol, true)

    return tokens, tokenTypes, lines, cols, spaced
end

function Lexer:notEof()
    return self.pos <= #self.input
end

--- Lexes a number, keeping its text exactly as written.
--- @return string
function Lexer:takeNumber()
    local input, start = self.input, self.pos
    if self.options.ppNumbers then
        local stop = start
        while true do
            local c = input:sub(stop, stop)
            if c:find("^[%w_.]") then
                stop = stop + 1
            elseif (c == "+" or c == "-") and input:sub(stop - 1, stop - 1):find("^[eEpP]") then
                stop = stop + 1
            else
                break
            end
        end
        self.pos = stop
        return input:sub(start, stop - 1)
    end
    local last = select(2, input:find("^0[xX]%x+", start))
    if not last then
        last = select(2, input:find("^%d+", start))
        last = select(2, input:find("^%.%d+", last + 1)) or last
        last = select(2, input:find("^[eE][+-]?%d+", last + 1)) or last
    end
    last = select(2, input:find("^[uUlLfF]+", last + 1)) or last
    if ident[input:sub(last + 1, last + 1)] then
        self:fail("Malformed number.")
    end
    self.pos = last + 1
    return input:sub(start, last)
end

--- Lexes a single token, starting at a non-blank character.
--- @return Token token, TokenType tokenType
function Lexer:lexToken()
    local c = self:peek()

    local lookahead = self.lookaheads[c]
    if lookahead then
        for i = lookahead, 1, -1 do
            local token = self:take(i)
            local action = self.tokens[token]
            if action then
                if action == true then
                    self.pos = self.pos + #token
                    return token, "punctuation"
                else
                    -- Note: action is responsible for advancing the position and returning the token's type
                    -- Disabled because returning nil is valid and doesn't add anything to the token array
                    ---@diagnostic disable-next-line: return-type-mismatch
                    return action(self)
                end
            end
        end
    end

    if identStarter[c] then
        local identifier = self:takeWhile(ident)
        if self.keywords[identifier] then
            return identifier, "keyword"
        end
        return identifier, "identifier"
    elseif digit[c] then
        return self:takeNumber(), "number"
    end

    self:fail("Unexpected character " .. string.format("%q", c) .. ".")
    --- @diagnostic disable-next-line: missing-return
end

return Lexer
