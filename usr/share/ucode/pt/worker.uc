'use strict';
const jobs = require('pt.jobs');
const registry = require('pt.operations');
exit(jobs.work(ARGV[0], ARGV[1], registry) ? 0 : 1);
