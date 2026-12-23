local tokenCombinators = {}

--- @param token string
function tokenCombinators.token(token)
    --- @param parser Parser
    return function(parser)
        return parser:consume(token)
    end
end

--- @param expected string
function tokenCombinators.checkToken(expected)
    --- @param parser Parser
    return function(parser)
        local token = parser:peek()
        if expected == token then
            return expected
        end
        parser:fail("Expected '" .. expected .. "', got '" .. token .. "'.")
    end
end

function tokenCombinators.eof(parser)
    local token, tt = parser:peek()
    if tt ~= "eof" then
        parser:fail("Expected EOF, got '" .. token .. "'.")
    end
    return true
end

---@generic T
---@param token string
---@param parsable Parsable<T>
---@return Parsable<T>
function tokenCombinators.after(token, parsable)
    --- @param parser Parser
    return function(parser)
        parser:consume(token)
        return parser:accept(parsable)
    end
end

---@generic T
---@param token string
---@param parsable Parsable<T>
---@return Parsable<T | nil>
function tokenCombinators.ifAfter(token, parsable)
    --- @param parser Parser
    return function(parser)
        if parser:isNext(token) then
            return parser:accept(parsable)
        end
    end
end

---@generic T
---@param parsable Parsable<T>
---@param token string
---@return Parsable<T>
function tokenCombinators.before(parsable, token)
    --- @param parser Parser
    return function(parser)
        local result = parser:accept(parsable)
        parser:consume(token)
        return result
    end
end

---@generic T
---@param startToken string
---@param parsable Parsable<T>
---@param endToken string
---@return Parsable<T>
function tokenCombinators.surrounded(startToken, parsable, endToken)
    --- @param parser Parser
    return function(parser)
        parser:consume(startToken)
        local result = parser:accept(parsable)
        parser:consume(endToken)
        return result
    end
end

---Parses a comma-separated list of items
---@generic T
---@param parsable Parsable<T>
---@param closing string?
---@param isTrailingCommaAllowed boolean?
---@return Parsable<T[]>
function tokenCombinators.commaSeparated(parsable, closing, isTrailingCommaAllowed)
    if closing then
        --- @param parser Parser
        return function(parser)
            local list = {}
            if not parser:isNext(closing) then
                repeat
                    if isTrailingCommaAllowed and parser:check(closing) then
                        break
                    end
                    list[#list + 1] = parser:accept(parsable)
                until not parser:isNext(",")

                parser:consume(closing)
            end

            return list
        end
    else
        --- @param parser Parser
        return function(parser)
            local list = {}
            -- Does not allow trailing commas
            repeat
                list[#list + 1] = parser:accept(parsable)
            until not parser:isNext(",")

            return list
        end
    end
end

--- Parses a parenthesized comma-separated list of `parsable`s
---@generic T
---@param parsable Parsable<T>
---@return Parsable<T[]>
function tokenCombinators.parenthesizedList(parsable)
    return tokenCombinators.after("(", tokenCombinators.commaSeparated(parsable, ")"))
end

--- Parses a brace-enclosed block of `statement`s.
--- @generic T
--- @param statement Parsable<T>
--- @return Parsable<T[]>
function tokenCombinators.braceBlock(statement)
    return tokenCombinators.after("{", tokenCombinators.repeatedUntil(statement, tokenCombinators.token "}"))
end

--- Parses an indented block of `statement`s, one per line. Needs a lexer with `indent` on.
--- @generic T
--- @param statement Parsable<T>
--- @return Parsable<T[]>
function tokenCombinators.indentedBlock(statement)
    --- @param parser Parser
    return function(parser)
        parser:consume("<indent>")
        local list = {}
        repeat
            list[#list + 1] = parser:accept(statement)
        until not parser:isNext("<newline>")
        parser:consume("<dedent>")
        return list
    end
end

---Repeatedly parses a parsable until it cannot anymore
---@generic T
---@param parsable Parsable<T>
---@return Parsable<T[]>
function tokenCombinators.repeatedly(parsable)
    --- @param parser Parser
    return function(parser)
        local list = {}

        local ok, object = parser:try(parsable)
        while ok do
            list[#list + 1] = object
            ok, object = parser:try(parsable)
        end
        return list
    end
end

---Repeatedly parses a parsable until `untilParsable` suceeds parsing
---@generic T
---@param parsable Parsable<T>
---@param untilParsable Parsable
---@return Parsable<T>
function tokenCombinators.repeatedUntil(parsable, untilParsable)
    --- @param parser Parser
    return function(parser)
        -- TODO: needs testing
        local accept = parser.accept
        local list = {}

        while true do
            -- A failed check for the end is not an error worth reporting
            local furthest = parser.furthest
            if parser:try(untilParsable) then break end
            parser.furthest = furthest
            list[#list + 1] = accept(parser, parsable)
        end
        return list
    end
end

-- TODO: group parsables by "starter" field
--- @param parsables Parsable[]
function tokenCombinators.either(parsables)
    local withStarter, withoutStarter = {}, {}
    for i = 1, #parsables do
        local parsable = parsables[i]

        if type(parsable) == "table" and parsable.starter then
            withStarter[parsable.starter] = parsable
        else
            withoutStarter[#withoutStarter + 1] = parsable
        end
    end

    --- @param parser Parser
    return function(parser)
        local token = parser:peek()
        local starterParser = withStarter[token]
        if starterParser then
            return starterParser:parse(parser)
        end

        for i = 1, #withoutStarter do
            local ok, result = parser:try(withoutStarter[i])
            if ok then
                return result
            end
        end
        -- Maybe make this error more detailed?
        -- Include parsable names?
        parser:fail("Failed to parse either option.")
    end
end

--- Matches one of the given tokens, skipping over it if matched.
--- @param tokens Token[]
--- @return Parser<Token>
function tokenCombinators.eitherToken(tokens)
    local tokenSet = {}
    for i = 1, #tokens do
        tokenSet[tokens[i]] = true
    end

    return function(parser)
        local token = parser:peek()
        if tokenSet[token] then
            parser:skip()
            return token
        end
        parser:fail("Expected one of: " .. table.concat(tokens, ", "))
    end
end

---Verifies a parsed object
---@generic T
---@param parsible Parsable<T>
---@param verifier fun(T): boolean
---@return Parsable<T>
function tokenCombinators.verify(parsible, verifier)
    --- @param parser Parser
    return function(parser)
        local object = parser:accept(parsible)
        if not verifier(object) then parser:fail("Invalid value.") end
        return object
    end
end

function tokenCombinators.errContext(parsible, message)
    return function(parser)
        local ok, result = parser:try(parsible)
        if not ok then
            parser:fail(message)
        end
        return result
    end
end

return tokenCombinators
