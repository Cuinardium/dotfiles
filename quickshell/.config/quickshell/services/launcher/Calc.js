.pragma library

// Arithmetic evaluator for the launcher: tokenizer + shunting-yard to RPN,
// then a stack evaluation. No eval(), so a query can't run code.
//
// Supports + - * / % ^ (right-associative), parentheses, unary minus/plus,
// decimals (with "." or ","), the constants pi and e, and a few functions.

const FUNCTIONS = {
    sqrt: Math.sqrt,
    sin: Math.sin,
    cos: Math.cos,
    tan: Math.tan,
    log: Math.log10,
    ln: Math.log,
    abs: Math.abs,
    round: Math.round,
    floor: Math.floor,
    ceil: Math.ceil
};

const CONSTANTS = {
    pi: Math.PI,
    e: Math.E
};

// precedence, right-associative
const OPERATORS = {
    "+": [1, false],
    "-": [1, false],
    "*": [2, false],
    "/": [2, false],
    "%": [2, false],
    "neg": [3, true],
    "^": [4, true]
};

function tokenize(input) {
    const tokens = [];
    let i = 0;
    while (i < input.length) {
        const c = input[i];
        if (c === " " || c === "\t") {
            i++;
        } else if ((c >= "0" && c <= "9") || ((c === "." || c === ",") && /[0-9]/.test(input[i + 1] || ""))) {
            let j = i;
            while (j < input.length && /[0-9.,]/.test(input[j]))
                j++;
            const text = input.slice(i, j).replace(/,/g, ".");
            if ((text.match(/\./g) || []).length > 1)
                throw new Error(`Bad number "${input.slice(i, j)}"`);
            tokens.push({ type: "num", value: parseFloat(text) });
            i = j;
        } else if (/[a-zA-Z]/.test(c)) {
            let j = i;
            while (j < input.length && /[a-zA-Z0-9]/.test(input[j]))
                j++;
            const name = input.slice(i, j).toLowerCase();
            if (name in FUNCTIONS)
                tokens.push({ type: "fn", value: name });
            else if (name in CONSTANTS)
                tokens.push({ type: "num", value: CONSTANTS[name] });
            else
                throw new Error(`Unknown name "${name}"`);
            i = j;
        } else if ("+-*/%^".includes(c)) {
            tokens.push({ type: "op", value: c });
            i++;
        } else if (c === "×") {
            tokens.push({ type: "op", value: "*" });
            i++;
        } else if (c === "÷") {
            tokens.push({ type: "op", value: "/" });
            i++;
        } else if (c === "(" || c === ")") {
            tokens.push({ type: c });
            i++;
        } else {
            throw new Error(`Unexpected "${c}"`);
        }
    }
    return tokens;
}

function toRpn(tokens) {
    const out = [];
    const stack = [];
    // Whether the previous token ends an operand, to tell binary from unary.
    let afterOperand = false;
    for (const t of tokens) {
        if (t.type === "num") {
            if (afterOperand)
                throw new Error("Missing operator");
            out.push(t);
            afterOperand = true;
        } else if (t.type === "fn") {
            if (afterOperand)
                throw new Error("Missing operator");
            stack.push(t);
        } else if (t.type === "op") {
            let op = t.value;
            if (!afterOperand) {
                if (op === "+")
                    continue;
                if (op !== "-")
                    throw new Error(`Missing operand before "${op}"`);
                op = "neg";
            }
            const [prec, right] = OPERATORS[op];
            while (stack.length > 0) {
                const top = stack[stack.length - 1];
                if (top.type !== "op")
                    break;
                const [topPrec] = OPERATORS[top.value];
                // A unary minus on the stack must not pop a "^" that follows
                // it: -2^2 is -(2^2).
                if (topPrec > prec || (topPrec === prec && !right))
                    out.push(stack.pop());
                else
                    break;
            }
            stack.push({ type: "op", value: op });
            afterOperand = false;
        } else if (t.type === "(") {
            if (afterOperand)
                throw new Error("Missing operator");
            stack.push(t);
        } else if (t.type === ")") {
            if (!afterOperand)
                throw new Error("Missing operand");
            while (stack.length > 0 && stack[stack.length - 1].type !== "(")
                out.push(stack.pop());
            if (stack.length === 0)
                throw new Error("Unbalanced parentheses");
            stack.pop();
            if (stack.length > 0 && stack[stack.length - 1].type === "fn")
                out.push(stack.pop());
            afterOperand = true;
        }
    }
    if (!afterOperand)
        throw new Error("Incomplete expression");
    while (stack.length > 0) {
        const t = stack.pop();
        if (t.type === "(")
            throw new Error("Unbalanced parentheses");
        if (t.type === "fn")
            throw new Error(`${t.value} needs parentheses`);
        out.push(t);
    }
    return out;
}

function run(rpn) {
    const stack = [];
    for (const t of rpn) {
        if (t.type === "num") {
            stack.push(t.value);
        } else if (t.type === "fn") {
            stack.push(FUNCTIONS[t.value](stack.pop()));
        } else if (t.value === "neg") {
            stack.push(-stack.pop());
        } else {
            const b = stack.pop();
            const a = stack.pop();
            switch (t.value) {
            case "+": stack.push(a + b); break;
            case "-": stack.push(a - b); break;
            case "*": stack.push(a * b); break;
            case "/": stack.push(a / b); break;
            case "%": stack.push(a % b); break;
            case "^": stack.push(Math.pow(a, b)); break;
            }
        }
    }
    return stack[0];
}

// Rounds off float noise (0.1 + 0.2) without hiding real precision.
function format(value) {
    if (Number.isInteger(value) && Math.abs(value) < 1e21)
        return String(value);
    return String(Number(value.toPrecision(12)));
}

// Returns { ok: true, value, text } or { ok: false, error }.
function evaluate(input) {
    try {
        const tokens = tokenize(input);
        if (tokens.length === 0)
            return { ok: false, error: "Type an expression" };
        const value = run(toRpn(tokens));
        if (!isFinite(value))
            return { ok: false, error: isNaN(value) ? "Not a number" : "Division by zero" };
        return { ok: true, value: value, text: format(value) };
    } catch (e) {
        return { ok: false, error: e.message };
    }
}

// Whether an apps-mode query is meant as arithmetic: it has a digit and an
// operator or function, and evaluates. "7zip" or "f-1" never qualify.
function looksLikeMath(input) {
    if (!/[0-9]/.test(input))
        return false;
    if (!/[+\-*/%^×÷]|[a-z]+\s*\(/i.test(input))
        return false;
    return evaluate(input).ok;
}
