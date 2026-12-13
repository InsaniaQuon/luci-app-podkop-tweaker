'use strict';
const config = require('pt.config'), io = require('pt.io');

// Locate complete option/list tokens, including continuations and adjacent quoted fragments.
// Native libuci, not this span scanner, decides the meaning of the candidate.
function scan(raw, visit) {
	const lines = [];
	let words = [], word = '', start = -1, quote, comment = false;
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
					if (visit) visit(words);
					else push(lines, words);
				}
				words = [];
				comment = false;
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

return { scan, batch };
