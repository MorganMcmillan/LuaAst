local Lexer = require("Lexer")
local combinators = require("charCombinators")

local lexer = Lexer:new {
    "+",
    ",",
    "fn",
    "(",
    ")",
    "->",
    ['"'] = combinators.string('"'),
    ["'"] = combinators.string("'"),
}

local function lex(input)
    local tokens, tokenTypes = lexer:lex(input)
    local out = {}
    for i, token in ipairs(tokens) do
        out[i] = tokenTypes[i] .. ":" .. token
    end
    return table.concat(out, " ")
end

assert(lex("fn foo(a, b) -> a + b + 100") == "keyword:fn identifier:foo punctuation:( identifier:a punctuation:, "
    .. "identifier:b punctuation:) punctuation:-> identifier:a punctuation:+ identifier:b punctuation:+ number:100 eof:eof")
assert(lex([["Hello, World!", 'Mini string!']]) == "string:Hello, World! punctuation:, string:Mini string! eof:eof")
assert(lex([["a\n\"b\" \x41"]]) == 'string:a\n"b" A eof:eof')
assert(not pcall(lex, '"unterminated'))
