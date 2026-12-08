"use strict";

/**
 * Map an XQSuite JSON report into node:test cases.
 * Inspired by exist-markdown's mocha bridge, updated for Node 24 builtins
 * (node:test, fetch, assert) — no mocha/chai.
 *
 * Expects the app package deployed (npm run deploy:dev) so test/xqs ships in the xar.
 * Override with XQS_URL; auth via EXISTDB_USER / EXISTDB_PASS (or XQS_CREDENTIALS).
 */

const { test } = require("node:test");
const assert = require("node:assert/strict");
const http = require("node:http");
const { listSuiteModules, moduleUrl, runnerFansOut } = require("./xqSuite-modules");

const defaultUrl = "http://127.0.0.1:8080/exist/rest/db/apps/BetMasWeb/test/xqs/test-runner.xq";
const url = process.env.XQS_URL || defaultUrl;
const credentials =
	process.env.XQS_CREDENTIALS || `${process.env.EXISTDB_USER || "admin"}:${process.env.EXISTDB_PASS || ""}`;

function authHeaders() {
	if (!credentials || credentials === ":") return {};
	return {
		Authorization: `Basic ${Buffer.from(credentials).toString("base64")}`,
	};
}

// Plain node:http instead of fetch(): fetch's underlying undici dispatcher
// has a fixed 300s default headersTimeout with no per-call override exposed
// on fetch() itself (undici isn't a project dependency, so importing Agent/
// setGlobalDispatcher to raise it isn't available either). The full runner
// is one HTTP request per module, each under the server watchdog (the runner
// declares exist:timeout). node:http has no client-side ceiling.
function fetchReport(target) {
	return new Promise((resolve, reject) => {
		http
			.get(target, { headers: authHeaders() }, (res) => {
				const chunks = [];
				res.on("data", (chunk) => chunks.push(chunk));
				res.on("error", reject);
				res.on("end", () => {
					const body = Buffer.concat(chunks).toString("utf8");
					try {
						assert.ok(
							res.statusCode >= 200 && res.statusCode < 300,
							`XQSuite runner HTTP ${res.statusCode}: ${body.slice(0, 500)}`,
						);
						resolve(JSON.parse(body));
					} catch (err) {
						if (err instanceof SyntaxError) {
							reject(new Error(`XQSuite runner returned non-JSON: ${body.slice(0, 500)}`));
						} else {
							reject(err);
						}
					}
				});
			})
			.on("error", reject);
	});
}

function casesFromSuite(suite) {
	if (!suite || suite.testcase === undefined) return [];
	return Array.isArray(suite.testcase) ? suite.testcase : [suite.testcase];
}

// An XQSuite failure record splits the three useful parts across fields:
// `message` ("assertEquals failed."), the expected value in `#text`, and the
// value the test actually returned in the sibling `output` key. Reporting only
// `message` makes every failing assertion read identically, so include all of
// them when they are available.
function describeOutcome(xqstCase, node) {
	const parts = [node.message || JSON.stringify(node)];
	const expected = node["#text"];
	const actual = xqstCase.output;
	if (expected !== undefined || actual !== undefined) {
		parts.push(`expected ${JSON.stringify(expected ?? null)}, got ${JSON.stringify(actual ?? null)}`);
	}
	return parts.join(" — ");
}

function assertCase(xqstCase) {
	if (Object.hasOwn(xqstCase, "failure")) {
		assert.fail(`Function ${xqstCase.class} ${describeOutcome(xqstCase, xqstCase.failure)}`);
	}
	if (Object.hasOwn(xqstCase, "error")) {
		assert.fail(`Function ${xqstCase.class} ${describeOutcome(xqstCase, xqstCase.error)}`);
	}
}

async function assertReport(report, st) {
	assert.ok(report.testsuite, `XQSuite runner returned no testsuite: ${JSON.stringify(report).slice(0, 500)}`);
	const suites = Array.isArray(report.testsuite) ? report.testsuite : [report.testsuite];
	let sawCase = false;
	for (const suite of suites) {
		const cases = casesFromSuite(suite);
		for (const xqstCase of cases) {
			sawCase = true;
			await st.test(xqstCase.name, () => assertCase(xqstCase));
		}
	}
	if (!sawCase) st.skip("no test cases defined");
}

test("XQSuite", async (t) => {
	// run-*.xq URLs stay a single request. test-runner.xq is one module each,
	// so a timeout names the file instead of dying inside the whole suite.
	const modules = runnerFansOut(url) ? listSuiteModules(__dirname) : [null];
	for (const moduleName of modules) {
		const target = moduleName ? moduleUrl(url, moduleName) : url;
		const title = moduleName ? moduleName.replace(/^.*\//, "") : "suite";
		await t.test(title, async (st) => {
			await assertReport(await fetchReport(target), st);
		});
	}
});
