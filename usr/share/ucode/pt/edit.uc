'use strict';
const config = require('pt.config'), io = require('pt.io');

// Locate complete option/list tokens, including continuations and adjacent quoted fragments.
// Native libuci, not this span scanner, decides the meaning of the candidate.
function scan(raw, visit) {
	const lines = [];
	let words = [], word = '', start = -1, lineStart = 0, quote, comment = false;
	for (let i = 0; i <= length(raw); i++) {
		const ch = i == length(raw) ? '\n' : substr(raw, i, 1);
		if (comment && ch != '\n') continue;
		if (!quote && (ch == '#' || ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n')) {
			if (start >= 0) {
				push(words, { value: word, start, end: i });
				start = -1;
				word = '';
			}
			if (ch == '#') comment = true;
			if (ch == '\n') {
				if (length(words)) {
					if (visit) visit(words, lineStart, min(i + 1, length(raw)), comment);
					else push(lines, words);
				}
				words = [];
				comment = false;
				lineStart = i + 1;
			}
			continue;
		}
		if (start < 0) start = i;
		if (ch == '\\' && quote != "'") {
			const next = substr(raw, ++i, 1);
			if (next != '\n') word += next;
		} else if (quote && ch == quote) quote = null;
		else if (!quote && (ch == '"' || ch == "'")) quote = ch;
		else word += ch;
	}
	assert(!quote, 'Unterminated UCI token');
	return lines;
}

function batch(raw, changes) {
	const expected = config.parse(raw), wanted = {}, counts = {}, chunks = [];
	for (let ch in changes) {
		const name = `${ch.section}:${ch.field}:${ch.pos}`;
		assert(!exists(wanted, name), 'Duplicate UCI edit');
		wanted[name] = ch;
		const s = expected[ch.section];
		if (ch.kind == 'url') s[ch.field] = ch.next;
		else s[ch.field][ch.pos] = ch.next;
	}
	let section, from = 0;
	for (let tokens in scan(raw)) {
		const verb = tokens[0].value;
		if (verb == 'config') { section = tokens[2]?.value; continue; }
		if (!section || !(verb in ['option','list'])) continue;
		const field = tokens[1]?.value, prefix = `${section}:${field}:`;
		const pos = counts[prefix] ?? 0;
		counts[prefix] = pos + 1;
		const name = prefix + pos;
		const ch = wanted[name];
		if (!ch) continue;
		const value = tokens[2];
		assert(verb == (ch.kind == 'url' ? 'option' : 'list') &&
			length(tokens) == 3 && value.value === ch.prior, 'UCI slot changed');
		push(chunks, substr(raw, from, value.start - from), io.quote(ch.next));
		from = value.end;
		delete wanted[name];
	}
	assert(!length(wanted), 'Cannot locate every UCI slot');
	push(chunks, substr(raw, from));
	const candidate = join('', chunks);
	assert(io.stringify(config.parse(candidate)) === io.stringify(expected), 'Unexpected UCI change');
	return candidate;
}

function equal(a, b, ranges) {
	if (ranges && type(a) == 'int' && type(b) == 'string') return '' + a === b;
	if (type(a) != type(b)) return false;
	if (type(a) == 'array') {
		if (length(a) != length(b)) return false;
		for (let i, item in a) if (!equal(item, b[i], ranges)) return false;
		return true;
	}
	if (type(a) != 'object') return a === b;
	if (length(a) != length(b)) return false;
	for (let k, v in a) if (!exists(b, k) || !equal(v, b[k], ranges)) return false;
	return true;
}

// Edit only the specified scalar options. Null removes an option. No UCI
// re-export: retain comments, list ordering and every unrelated source byte.
function options(raw, section, kind, changes) {
	assert(match(section, /^[a-zA-Z0-9_]+$/) && match(kind, /^[a-zA-Z0-9_]+$/));
	const expected = config.parse(raw), found = expected[section], missing = { ...changes };
	const chunks = [];
	let from = 0, inside = false, seen = false;
	for (let name, value in changes) {
		assert(match(name, /^[a-zA-Z0-9_]+$/) && (value == null || type(value) == 'string'));
		if (found) {
			if (value == null) delete found[name];
			else found[name] = value;
		}
	}
	function append(end) {
		push(chunks, substr(raw, from, end - from));
		from = end;
		for (let name, value in missing) {
			if (value == null) continue;
			if (end && substr(raw, end-1, 1) != '\n') push(chunks, '\n');
			push(chunks, `\toption ${name} ${io.quote(value)}\n`);
		}
	}
	scan(raw, (words, lineStart, lineEnd, comment) => {
		const verb = words[0].value, key = words[1]?.value, token = words[2];
		if (verb == 'config') {
			if (inside) append(lineStart);
			inside = token?.value === section;
			if (inside) {
				assert(!seen && key === kind && found?.['.type'] === kind, 'Unexpected UCI section');
				seen = true;
			}
		} else if (inside && exists(changes, key)) {
			assert(verb == 'option' && length(words) == 3 && exists(missing, key), 'Ambiguous UCI option');
			const value = changes[key];
			// Remove the indentation and terminator with the option, but
			// leave an inline comment on its own line.
			const whole = value == null && !comment;
			const start = whole ? lineStart : value == null ? words[0].start : token.start;
			push(chunks, substr(raw, from, start - from));
			if (value != null) push(chunks, io.quote(value));
			from = whole ? lineEnd : token.end;
			delete missing[key];
		}
	});
	if (!seen) {
		assert(!found, 'Unsupported UCI section layout');
		push(chunks, substr(raw, from), `\nconfig ${kind} '${section}'\n`);
		from = length(raw);
	}
	if (inside || !seen) append(length(raw));
	else push(chunks, substr(raw, from));
	const out = join('', chunks), actual = config.parse(out);
	if (!seen) {
		const fresh = assert(actual[section]);
		assert(fresh['.type'] == kind);
		for (let name, value in changes) assert(fresh[name] === value);
		delete actual[section];
	}
	assert(equal(expected, actual), 'Unexpected UCI modification');
	return out;
}

return { scan, batch, options, equal };
