'use strict';
'require baseclass';

// Keep the request ID across a lost ACK. A read may be repeated; a POST never is.
function install(PT, operations) {
	const submit = PT.postJson;
	PT.postJson = function(url, params, cb, timeout, progress) {
		const operation = url.split('/').pop();
		if (!operations.includes(operation)) return submit(url, params, cb, timeout);
		const id = typeof params === 'string' && new URLSearchParams(params).get('restart_id') || PT.newOperationId();
		const query = `${PT.api}/job_status?operation=${operation}&id=${id}`;
		const deadline = Date.now() + (timeout || 180000);
		let ended = false, timer, watchdog;
		function cancel() {
			ended = true;
			clearTimeout(timer);
			clearTimeout(watchdog);
			window.removeEventListener('pagehide', cancel);
		}
		function finish(data, error, xhr) {
			if (ended) return;
			cancel();
			cb(data, error, xhr);
		}
		function uncertain(message) {
			finish(null, { kind: 'transport', message, unknown: true, job_id: id }, null);
		}
		function pending(job) {
			if (job?.id !== id || job.operation !== operation || job.unknown ||
				!['queued','running'].includes(job.state)) return false;
			if (progress) progress(job);
			timer = setTimeout(read, 500);
			return true;
		}
		function read() {
			if (ended) return;
			if (!PT.jobState) return result();
			PT.jobState(operation, id).then(job => {
				if (ended) return;
				if (!pending(job)) result();
			}, result);
		}
		function result() {
			if (ended) return;
			const left = deadline - Date.now();
			if (left <= 0) return uncertain('Job not confirmed. Refresh to check the result.');
			PT.getJson(query, (job, status) => {
				if (ended) return;
				if (job?.id === id && job.operation === operation) {
					if (job.state === 'failed' || job.state === 'completed') {
						const data = job.result;
						if (!data || typeof data !== 'object' || Array.isArray(data)) return uncertain('Invalid job result');
						if (job.state === 'failed' || data.error || data.success === false) {
							return finish(null, { kind: 'application', data, message: data.error || 'Operation failed',
								unknown: !!data.unknown, applied: !!data.applied, details: data.details, phase: data.phase,
								resume_available: data.resume_available === true, partial: data.partial === true }, { status });
						}
						return finish(data, null, { status });
					}
					if (pending(job)) return;
					return uncertain('Job interrupted or overdue');
				} else if (status === 403 || status === 401) return uncertain('Login required to verify the result');
				timer = setTimeout(read, 500);
			}, Math.min(5000, left));
		}
		window.addEventListener('pagehide', cancel);
		watchdog = setTimeout(() => uncertain('Job not confirmed. Refresh to check the result.'), timeout || 180000);
		if (params instanceof FormData) params.append('job_id', id);
		else params = `job_id=${id}` + (params ? '&' + params : '');
		submit(url, params, (ack, error, xhr) => {
			if (ended) return;
			if (error && !error.unknown && (error.kind === 'application' || (xhr?.status >= 400 && xhr.status < 500)))
				return finish(null, error, xhr);
			if (ack && (ack.id !== id || ack.operation !== operation)) return uncertain('Unexpected job response');
			read();
		}, Math.min(12000, timeout || 12000));
	};
}

return baseclass.extend({ install });
