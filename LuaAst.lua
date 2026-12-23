local Lexer = require("Lexer")
local Parser = require("Parser")
local ParseError = require("ParseError")

--- A facade for tokenizing input text and parsing it into an AST.
--- @param input string The input text to parse.
--- @param tokens { [integer]: string, [string]: true | fun(self): string } The tokens to use for parsing.
--- @param topLevel Parsable The top-level parser to use. This should ideally consume the entire input, including the ending eof token.
--- @param options? LexerOptions
--- Throws a ParseError (with `message`, `line` and `col`) if the input is invalid.
local function parse(input, tokens, topLevel, options)
    local lexer = Lexer:new(tokens, options)
    local parser = Parser:new(lexer:lex(input))
    local ok, result = pcall(parser.accept, parser, topLevel)
    if ok then return result end
    local furthest = parser.furthest
    if ParseError.is(result) and furthest and furthest.pos > (result.pos or 0) then
        result = furthest
    end
    error(result, 0)
end

return {
    parse = parse,
    ParseError = ParseError,
    tokenCombinators = require("tokenCombinators"),
    charCombinators = require("charCombinators"),
    charSets = require("charSets"),
    Ast = require("Ast"),
    Deferred = require("Deferred"),
    expression = require("expression"),
    literal = require("literal"),
}
