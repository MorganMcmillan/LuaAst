local Ast = require("Ast")
local cmb = require("tokenCombinators")
local Deferred = require("Deferred")
local identifier = require("literal").Identifier
local LuaAst = require("LuaAst")

--- @class Statement: Deferred, Ast
local Statement = Deferred:create()

--- @class Expression: Deferred, Ast, ToC
local Expression = Deferred:create()

local Block = cmb.repeatedly(Statement)

local Parameter = cmb.either {
    identifier,
    cmb.token "..."
}

--- @alias Body Statement[]

local Body = cmb.repeatedUntil(Statement, cmb.token "end")

--- @class FunctionDeclaration: Ast
--- @field name string
--- @field parameters string[]
--- @field body Statement[]
local FunctionDeclaration = Ast:extend("FunctionDeclaration")

FunctionDeclaration.starter = "function"
FunctionDeclaration.schema = {
    "name",
    Expression,
    "parameters",
    cmb.after("(", cmb.commaSeparated(Parameter, ")")),
    "body",
    Body
}

---@class MethodDeclaration: Ast
local MethodDeclaration = Ast:extend("MethodDeclaration")

MethodDeclaration.starter = "function"
MethodDeclaration.schema = {
    "name",
    Expression,
    "methodName",
    cmb.after(":", identifier),
    "parameters",
    cmb.after("(", cmb.commaSeparated(Parameter, ")")),
    "body",
    Body
}

--- @class DoStatement: Ast
--- @field body Body
local DoStatement = Ast:extend("DoStatement")

DoStatement.starter = "do"
DoStatement.schema = {
    "body",
    Body
}

--- @class ElseIf: Ast
local ElseIf = Ast:extend("ElseIf")

ElseIf.starter = "elseif"
ElseIf.schema = {
    "condition",
    Expression,
    "body",
    Block
}

--- @class IfStatement: Ast
local IfStatement = Ast:extend("IfStatement")

IfStatement.starter = "if"
IfStatement.schema = {
    "condition",
    Expression,
    "body",
    cmb.after("then", cmb.repeatedly(Statement)),
    "elseifs",
    cmb.repeatedUntil(ElseIf, cmb.either {
        cmb.token "end",
        cmb.checkToken "else"
    }),
    "else",
    cmb.ifAfter("else", Body)
}

--- @class WhileStatement: Ast
--- @field condition Expression
--- @field body Body
local WhileStatement = Ast:extend("WhileStatement")

WhileStatement.starter = "while"
WhileStatement.schema = {
    "condition",
    Expression,
    "body",
    cmb.after("do", Body)
}

--- @class RepeatUntilStatement: Ast
--- @field body Body
--- @field condition Expression
local RepeatUntilStatement = Ast:extend("RepeatUntilStatement")

RepeatUntilStatement.starter = "repeat"
RepeatUntilStatement.schema = {
    "body",
    Block,
    "condition",
    cmb.after("until", Expression)
}

--- @class NumericFor: Ast
--- @field variable string
--- @field first number
--- @field last number
--- @field step number?
--- @field body Body
local NumericFor = Ast:extend("NumericFor")

NumericFor.starter = "for"
NumericFor.schema = {
    "variable",
    identifier,
    "first",
    cmb.after("=", cmb.number),
    "last",
    cmb.after(",", cmb.number),
    "step",
    cmb.ifAfter(",", cmb.number),
    "body",
    cmb.after("do", Body)
}

--- @class GenericFor: Ast
--- @field variables string[]
--- @field expressions Expression[]
--- @field body Body
local GenericFor = Ast:extend("GenericFor")

GenericFor.starter = "for"
GenericFor.schema = {
    "variables",
    cmb.commaSeparated(identifier, "in"),
    "expressions",
    cmb.commaSeparated(Expression, "do"),
    "body",
    Body
}

--- Expressions

--- @class FunctionDefinition: Ast
local FunctionDefinition = Ast:extend("FunctionDefinition")

FunctionDefinition.starter = "function"
FunctionDefinition.schema = {
    "parameters",
    cmb.after("(", cmb.commaSeparated(Parameter, ")")),
    "body",
    Body
}

--- @class TableAssignment: Ast
local TableAssignment = Ast:extend("TableAssignment")

TableAssignment.schema = {
    "name", cmb.either {
    cmb.surrounded("[", Expression, "]"),
    identifier
},
    "value", cmb.after("=", Expression)
}

local TableField = cmb.either {
    TableAssignment,
    Expression
}

--- @class TableConstructor: Ast
--- @field fields table
local TableConstructor = Ast:extend("TableConstructor")

TableConstructor.starter = "{"
TableConstructor.schema = {
    "fields",
    cmb.commaSeparated(TableField, "}", true)
}

local expression = require("expression")

local ExpressionBase = expression {
    literal = cmb.either {
        require("literal").Number,
        identifier,
        FunctionDefinition,
        TableConstructor,
    },
    { { "or" }, "binary", "left" },
    { { "and" }, "binary", "left" },
    { { "==", "~=", "<", ">" }, "binary", "left" },
    { { "+", "-" }, "binary", "left" },
    { { "*", "/" }, "binary", "left" },
}

local function isAssignable(node)
    return node.__name == "Identifier"
end

local Assignment = Ast:extend("Assignment")
Assignment.schema = {
    "targets",
    cmb.commaSeparated(cmb.verify(Expression, isAssignable)),
    "values",
    cmb.after("=", cmb.commaSeparated(Expression)),
}

Expression:define(ExpressionBase)
Statement:define(cmb.either {
    FunctionDeclaration, DoStatement, IfStatement, WhileStatement, RepeatUntilStatement, Assignment,
})

local tokens = {
    "+", "-", "*", "/", "==", "~=", "<", ">", "=", "(", ")", "{", "}", "[", "]", ",", ":", ".", "...",
    "and", "or", "function", "end", "do", "if", "then", "else", "elseif", "while", "repeat", "until",
}

local function parse(input)
    return LuaAst.parse(input, tokens, cmb.repeatedUntil(Statement, cmb.eof))
end

local program = parse([[
function add(a, b)
    total = a + b
end
while total < 10 do
    total = total + 1
end
repeat
    x, y = 1, {2, 3}
until x == y
]])
assert(#program == 3)
assert(program[1].__name == "FunctionDeclaration" and #program[1].parameters == 2)
assert(program[2].__name == "WhileStatement" and program[2].condition.operator == "<")
assert(#program[3].body == 1 and #program[3].body[1].targets == 2)
assert(not pcall(parse, "1 = 2"))
