"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { listSuiteModules, moduleUrl, runnerFansOut } = require("./xqSuite-modules");

const xqsDir = __dirname;
const runnerPath = path.join(xqsDir, "test-runner.xq");
const runnerUrl = "http://127.0.0.1:8080/exist/rest/db/apps/BetMasWeb/test/xqs/test-runner.xq";

test("discovers every ts-*.xqm plus the production modules that carry tests", () => {
	const found = listSuiteModules(xqsDir);
	const onDisk = fs
		.readdirSync(xqsDir)
		.filter((name) => /^ts-[A-Za-z0-9-]+\.xqm$/.test(name))
		.sort();
	assert.deepEqual(found.slice(0, onDisk.length), onDisk);
	assert.ok(found.includes("xmldb:exist:///db/apps/BetMasWeb/modules/titlesData.xqm"));
	assert.ok(found.includes("xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm"));
	assert.equal(found.includes("catalog-oracle-lib.xqm"), false);
	assert.equal(found.length, onDisk.length + 2);
});

test("fans out only the full test-runner URL", () => {
	assert.equal(runnerFansOut(runnerUrl), true);
	assert.equal(runnerFansOut("http://127.0.0.1:8080/exist/rest/db/apps/BetMasWeb/test/xqs/run-idscan.xq"), false);
});

test("puts the module name in the query string", () => {
	assert.equal(moduleUrl(runnerUrl, "ts-refs.xqm"), `${runnerUrl}?module=ts-refs.xqm`);
	assert.equal(
		moduleUrl(runnerUrl, "xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm"),
		`${runnerUrl}?module=${encodeURIComponent("xmldb:exist:///db/apps/BetMasWeb/modules/locus.xqm")}`,
	);
});

test("test-runner opts out of the global watchdog and does not import the suite", () => {
	const src = fs.readFileSync(runnerPath, "utf8");
	const timeout = src.match(/declare option exist:timeout "(\d+)";/);
	assert.ok(timeout, "test-runner.xq must declare a positive exist:timeout");
	assert.ok(Number(timeout[1]) >= 600000);
	assert.equal(
		/^import module namespace ts/m.test(src),
		false,
		"static imports of every test module make one request compile the whole suite",
	);
});
