'use strict';
const io = require('pt.io');
const path = '/usr/bin/podkop';
// The only supported upstream is Podkop 0.7.24-r1. Verify the complete
// generator both before and after the synchronous save-function replacement.
const upstream = '5d245acb092884a40ed97699e7760b031be7399af8734fa63547b5f31c0d980d';
const previous = '8163313da3ff459b2db31bb379df105de808ad1ceabb2a32b9bc2f6fb673e325';
const current = '24bca0f900bc78455f5a2656fabfcb7d0ab8829c83fe2f19c8a9253ab649fdaa';
const body = `    # Podkop Tweaker synchronous outbound wrapper v1
    (
        umask 077
        config_get target settings config_path
        case "$target" in /*) ;; *) exit 1 ;; esac
        [ ! -L "$target" ] || exit 1
        lock=/var/lock/podkop-fragment.lock
        mkdir "$lock" || exit 1
        candidate=''
        cleanup() { [ -z "$candidate" ] || rm -f "$candidate"; rmdir "$lock"; }
        trap cleanup EXIT
        trap 'exit 1' HUP INT TERM
        snapshot() {
            [ ! -L "$target" ] || return 1
            if [ -f "$target" ]; then sha256sum < "$target"
            elif [ ! -e "$target" ]; then echo missing
            else return 1; fi
        }
        baseline=$(snapshot) || exit 1
        candidate=$(mktemp "` + '${target}' + `.pt-outbound.XXXXXX") || exit 1
        sing_box_cm_save_config_to_file "$config" "$candidate" || exit 1
        /usr/bin/ucode /usr/share/ucode/pt/generator.uc generate "$candidate" || exit 1
        sing_box_config_check "$candidate" || exit 1
        updated=$(sha256sum < "$candidate") || exit 1
        current=$(snapshot) || exit 1
        [ "$current" = "$baseline" ] || exit 1
        if [ "$current" != "$updated" ]; then
            mv -f "$candidate" "$target" || exit 1
            candidate=''
        fi
    ) || { log "Outbound wrapper: configuration not published; start aborted" "fatal"; exit 1; }
}
`;

function candidate(raw) {
	const hash = io.sha256(raw);
	if (hash === current) return raw;
	assert(hash in [previous, upstream], 'Unsupported Podkop generator revision');
	const head = '\nsing_box_save_config() {\n', tail = '\nsing_box_config_check() {';
	const start = index(raw, head), end = index(raw, tail);
	assert(start > 0 && end > start);
	const next = substr(raw, 0, start + length(head)) + body + substr(raw, end);
	assert(io.sha256(next) === current, 'Unexpected generator candidate');
	return next;
}

function legacy() {
	return index(io.read('/etc/init.d/podkop', 131072), '/usr/bin/podkop-fragment-patch.sh') >= 0 ||
		!!io.stat('/etc/init.d/podkop.orig') || !!io.stat('/etc/rc.d/S99podkop-fragment');
}

function ready() {
	return io.sha256(io.read(path, 262144)) === current && !legacy();
}

function install() {
	return io.locked('podkop', () => {
		const old = io.read(path, 262144), next = candidate(old);
		assert(!legacy(), 'Delayed Fragment integration must be retired first');
		if (next !== old) io.staged(path, next, (temp, commit) => {
			assert(io.exec(['/bin/sh','-n',temp], 5).success, 'Generator syntax check failed');
			commit(old, 0755);
		});
		assert(ready(), 'Cannot confirm generator installation');
		return { success: true };
	});
}

return { candidate, legacy, ready, install, upstream, previous, current };
