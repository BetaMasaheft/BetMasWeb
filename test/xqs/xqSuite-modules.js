"use strict";

const fs = require("node:fs");

// Production modules that carry %test annotations. They live outside test/xqs,
// so filename discovery does not see them.
const EXTRA_MODULES = [
	"xmldb:exist:///db/apps/BetMasWeb/modules/titlesData.xqm",
	"xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm",
];

const TS_MODULE = /^ts-[A-Za-z0-9-]+\.xqm$/;

function listSuiteModules(dir) {
	const names = fs
		.readdirSync(dir)
		.filter((name) => TS_MODULE.test(name))
		.sort();
	return names.concat(EXTRA_MODULES);
}

// Dedicated run-*.xq files are already one module. Only the full runner fans out.
function runnerFansOut(targetUrl) {
	return new URL(targetUrl).pathname.endsWith("/test-runner.xq");
}

function moduleUrl(baseUrl, moduleName) {
	const target = new URL(baseUrl);
	target.searchParams.set("module", moduleName);
	return target.toString();
}

module.exports = {
	EXTRA_MODULES,
	listSuiteModules,
	runnerFansOut,
	moduleUrl,
};
