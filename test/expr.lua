local Ast = require("Ast")
local combinators = require("tokenCombinators")
local charCombinators = require("charCombinators")
local literal = require("literal")
local Deferred = require("Deferred")
local expression = require("expression")
local LuaAst = require("LuaAst")

local ExprDeferred = Deferred:create() --[[@as Expression]]

local Literal = combinators.either {
    literal.Identifier,
    literal.String,
    literal.Number,
    combinators.surrounded("(", ExprDeferred, ")")
}

local FunctionCall = Ast:extend("FunctionCall")
FunctionCall.starter = "("
FunctionCall.schema = { "arguments", combinators.commaSeparated(ExprDeferred, ")") }

local Subscript = Ast:extend("Subscript")
Subscript.starter = "["
Subscript.schema = { "index", combinators.before(ExprDeferred, "]") }

local Field = Ast:extend("Field")
Field.starter = "."
Field.schema = { "name", literal.Identifier }

local MethodCall = Ast:extend("MethodCall")
MethodCall.starter = ":"
MethodCall.schema = {
    "method",
    literal.Identifier,
    "arguments",
    combinators.parenthesizedList(ExprDeferred),
}

local Expression = expression {
    literal = Literal,
    { { 'or' },                             "binary",          "left" },
    { { 'and' },                            "binary",          "left" },
    { { '==', '~=', '<', '<=', '>', '>=' }, "binary",          "left" },
    { { '|' },                              "binary",          "left" },
    { { '&' },                              "binary",          "left" },
    { { '<<', '>>' },                       "binary",          "left" },
    { { '..' },                             "binary",          "right" },
    { { '+', '-' },                         "binary",          "left" },
    { { '*', '/', '%' },                    "binary",          "left" },
    { { '-', '#' },                         "prefix",          "left" },
    { { '^' },                              "binary",          "right" },
    { ['('] = FunctionCall,                 ['['] = Subscript, ['.'] = Field, [':'] = MethodCall },
}

ExprDeferred:define(Expression)

local tokens = {
    "+", "-", "*", "/", "%", "^", "&", "|", "==", "~=", "<", "<=", ">", ">=", "<<", ">>", "#", "..",
    "and", "or", "(", ")", "[", "]", ".", ":", ",",
    ['"'] = charCombinators.string('"'),
}

local function parse(input)
    return LuaAst.parse(input, tokens, combinators.before(Expression, "eof"))
end

local call = parse("foo.fn(1 + 2)")
assert(call.__name == "FunctionCall")
assert(call.operand.__name == "Field" and call.operand.name.value == "fn")
assert(call.arguments[1].operator == "+")

local sum = parse("a + b * -c[1]:d()")
assert(sum.operator == "+" and sum.right.operator == "*")

local ok, err = pcall(parse, "1 +")
assert(not ok and err.line == 1)
