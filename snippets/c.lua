local ls = require("luasnip")
local s = ls.snippet
local t = ls.text_node
local i = ls.insert_node
local fmt = require("luasnip.extras.fmt").fmt
local rep = require("luasnip.extras").rep

return {
	-- Main function
	s("main", {
		t("#include <stdio.h>"),
		t({ "", "" }),
		t({ "", "int main(int argc, char *argv[]) {" }),
		t({ "", "    " }),
		i(1),
		t({ "", "    return 0;" }),
		t({ "", "}" }),
	}),

	-- Main function (void)
	s("mainv", {
		t("#include <stdio.h>"),
		t({ "", "" }),
		t({ "", "int main(void) {" }),
		t({ "", "    " }),
		i(1),
		t({ "", "    return 0;" }),
		t({ "", "}" }),
	}),

	-- Include header
	s("inc", {
		t("#include <"),
		i(1, "stdio.h"),
		t(">"),
	}),

	-- Include local header
	s("incl", {
		t('#include "'),
		i(1, "header.h"),
		t('"'),
	}),

	-- printf
	s("pf", {
		t('printf("'),
		i(1, "%s\\n"),
		t('", '),
		i(2, "value"),
		t(");"),
	}),

	-- printf with newline (no format args)
	s("pl", {
		t('printf("'),
		i(1, "Hello, World!"),
		t('\\n");'),
	}),

	-- scanf
	s("sf", {
		t('scanf("'),
		i(1, "%d"),
		t('", &'),
		i(2, "var"),
		t(");"),
	}),

	-- Function definition
	s("fn", {
		i(1, "void"),
		t(" "),
		i(2, "function_name"),
		t("("),
		i(3, "void"),
		t(") {"),
		t({ "", "    " }),
		i(4),
		t({ "", "}" }),
	}),

	-- Function declaration (prototype)
	s("fnp", {
		i(1, "void"),
		t(" "),
		i(2, "function_name"),
		t("("),
		i(3, "void"),
		t(");"),
	}),

	-- Struct definition
	s("st", {
		t("typedef struct {"),
		t({ "", "    " }),
		i(1, "int member"),
		t(";"),
		t({ "", "} " }),
		i(2, "StructName"),
		t(";"),
	}),

	-- Struct (tagged)
	s("stt", {
		t("struct "),
		i(1, "name"),
		t(" {"),
		t({ "", "    " }),
		i(2, "int member"),
		t(";"),
		t({ "", "};" }),
	}),

	-- Enum
	s("enum", {
		t("typedef enum {"),
		t({ "", "    " }),
		i(1, "VALUE_A"),
		t(","),
		t({ "", "    " }),
		i(2, "VALUE_B"),
		t(","),
		t({ "", "    " }),
		i(3, "VALUE_C"),
		t({ "", "} " }),
		i(4, "EnumName"),
		t(";"),
	}),

	-- If statement
	s("if", {
		t("if ("),
		i(1, "condition"),
		t(") {"),
		t({ "", "    " }),
		i(2),
		t({ "", "}" }),
	}),

	-- If-else
	s("ife", {
		t("if ("),
		i(1, "condition"),
		t(") {"),
		t({ "", "    " }),
		i(2),
		t({ "", "} else {" }),
		t({ "", "    " }),
		i(3),
		t({ "", "}" }),
	}),

	-- For loop
	s("for", {
		t("for (int "),
		i(1, "i"),
		t(" = 0; "),
		rep(1),
		t(" < "),
		i(2, "n"),
		t("; "),
		rep(1),
		t("++) {"),
		t({ "", "    " }),
		i(3),
		t({ "", "}" }),
	}),

	-- While loop
	s("while", {
		t("while ("),
		i(1, "condition"),
		t(") {"),
		t({ "", "    " }),
		i(2),
		t({ "", "}" }),
	}),

	-- Do-while loop
	s("dowhile", {
		t("do {"),
		t({ "", "    " }),
		i(1),
		t({ "", "} while (" }),
		i(2, "condition"),
		t(");"),
	}),

	-- Switch
	s("switch", {
		t("switch ("),
		i(1, "expr"),
		t(") {"),
		t({ "", "case " }),
		i(2, "value1"),
		t(":"),
		t({ "", "    " }),
		i(3),
		t({ "", "    break;" }),
		t({ "", "case " }),
		i(4, "value2"),
		t(":"),
		t({ "", "    " }),
		i(5),
		t({ "", "    break;" }),
		t({ "", "default:" }),
		t({ "", "    " }),
		i(6),
		t({ "", "    break;" }),
		t({ "", "}" }),
	}),

	-- Malloc
	s("mal", {
		i(1, "int"),
		t(" *"),
		i(2, "ptr"),
		t(" = ("),
		rep(1),
		t(" *)malloc("),
		i(3, "n"),
		t(" * sizeof("),
		rep(1),
		t("));"),
		t({ "", "if (" }),
		rep(2),
		t(" == NULL) {"),
		t({ "", '    fprintf(stderr, "Memory allocation failed\\n");' }),
		t({ "", "    exit(1);" }),
		t({ "", "}" }),
	}),

	-- Free
	s("free", {
		t("free("),
		i(1, "ptr"),
		t(");"),
		t({ "", "" }),
		rep(1),
		t(" = NULL;"),
	}),

	-- Header guard
	s("guard", {
		t("#ifndef "),
		i(1, "HEADER_H"),
		t({ "", "#define " }),
		rep(1),
		t({ "", "" }),
		t({ "", "" }),
		i(2),
		t({ "", "" }),
		t({ "", "#endif" }),
	}),

	-- Define macro
	s("def", {
		t("#define "),
		i(1, "NAME"),
		t(" "),
		i(2, "value"),
	}),

	-- Array declaration
	s("arr", {
		i(1, "int"),
		t(" "),
		i(2, "arr"),
		t("["),
		i(3, "10"),
		t("] = {"),
		i(4),
		t("};"),
	}),

	-- String (char array)
	s("str", {
		t("char "),
		i(1, "str"),
		t("["),
		i(2, "256"),
		t("];"),
	}),

	-- File open/close
	s("fopen", {
		t('FILE *'),
		i(1, "fp"),
		t(' = fopen("'),
		i(2, "filename.txt"),
		t('", "'),
		i(3, "r"),
		t('");'),
		t({ "", "if (" }),
		rep(1),
		t(" == NULL) {"),
		t({ "", '    perror("Error opening file");' }),
		t({ "", "    return 1;" }),
		t({ "", "}" }),
		t({ "", "" }),
		i(4),
		t({ "", "" }),
		t({ "", "fclose(" }),
		rep(1),
		t(");"),
	}),

	-- Pointer declaration
	s("ptr", {
		i(1, "int"),
		t(" *"),
		i(2, "ptr"),
		t(" = &"),
		i(3, "var"),
		t(";"),
	}),

	-- sizeof
	s("sof", {
		t("sizeof("),
		i(1, "type"),
		t(")"),
	}),
}
