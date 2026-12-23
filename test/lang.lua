local Ast = require("Ast")
local cmb = require("tokenCombinators")
local charCombinators = require("charCombinators")
local literal = require("literal")
local Deferred = require("Deferred")
local expression = require("expression")
local LuaAst = require("LuaAst")

local ExpressionDeferred = Deferred:create()

local Function = Ast:extend("Function")
Function.starter = "function"
Function.schema = {
    "name",
    literal.Identifier,
    "args",
    cmb.parenthesizedList(literal.Identifier),
    "body",
    cmb.after("{", cmb.repeatedUntil(ExpressionDeferred, cmb.token "}")),
}

local FunctionCall = Ast:extend("FunctionCall")
FunctionCall.starter = "("
FunctionCall.schema = { "arguments", cmb.commaSeparated(ExpressionDeferred, ")") }

local Literal = cmb.either {
    literal.Number,
    literal.String,
    literal.Identifier,
    cmb.surrounded("(", ExpressionDeferred, ")"),
    cmb.after("[", cmb.commaSeparated(ExpressionDeferred, "]")),
}

local Expression = expression {
    literal = Literal,
    { { '+', '-' },          "binary", "left" },
    { { '*', '/', '%' },     "binary", "left" },
    { ['('] = FunctionCall },
}

ExpressionDeferred:define(Expression)

local tokens = {
    "+", "-", "*", "/", "%", "(", ")", "[", "]", "{", "}", ",", "function",
    ['"'] = charCombinators.string('"'),
}

local input = [[function foo(a, b, c) {
    a + b * c
    a / 100
}

function nop() {}]]

local functions = LuaAst.parse(input, tokens, cmb.repeatedUntil(Function, cmb.eof))
assert(#functions == 2)
assert(#functions[1].args == 3 and #functions[1].body == 2)
assert(functions[1].body[1].right.operator == "*")
assert(functions[2].name.value == "nop" and #functions[2].body == 0)
