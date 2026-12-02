// generated from api.json - operations dispatched directly by controller.xql
// (no dedicated x-implementation module: static/view resources, list pages, suffix-based
// content negotiation, etc)

it("GET /{id}.xml (as /BAVet1.xml)", () => {
	cy.request({ url: "/BAVet1.xml", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /BAVet1.xml responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /BAVet1.xml responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /tei/{id}.xml (as /tei/BAVet1.xml)", () => {
	cy.request({ url: "/tei/BAVet1.xml", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /tei/BAVet1.xml responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /tei/BAVet1.xml responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /{id}.rdf (as /BAVet1.rdf)", () => {
	cy.request({ url: "/BAVet1.rdf", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /BAVet1.rdf responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /BAVet1.rdf responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /CAe{suffix} (as /CAe0001)", () => {
	cy.request({ url: "/CAe0001", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /CAe0001 responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /CAe0001 responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /search.html", () => {
	cy.request({ url: "/search.html", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /search.html responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /search.html responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /manuscripts/list", () => {
	cy.request({ url: "/manuscripts/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /persons/list", () => {
	cy.request({ url: "/persons/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /persons/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /persons/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /institutions/list", () => {
	cy.request({ url: "/institutions/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /institutions/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /institutions/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /ethnic/list", () => {
	cy.request({ url: "/ethnic/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /ethnic/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /ethnic/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /places/list", () => {
	cy.request({ url: "/places/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /places/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /places/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /narratives/list", () => {
	cy.request({ url: "/narratives/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /narratives/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /narratives/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /works/list", () => {
	cy.request({ url: "/works/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /works/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /works/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /studies/list", () => {
	cy.request({ url: "/studies/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /studies/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /studies/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /manuscripts/place/list", () => {
	cy.request({ url: "/manuscripts/place/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts/place/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts/place/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /manuscripts/{insid}/list (as /manuscripts/INS0003BAV/list)", () => {
	cy.request({ url: "/manuscripts/INS0003BAV/list", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts/INS0003BAV/list responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts/INS0003BAV/list responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /manuscripts", () => {
	cy.request({ url: "/manuscripts", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /works", () => {
	cy.request({ url: "/works", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /works responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /works responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /narratives", () => {
	cy.request({ url: "/narratives", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /narratives responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /narratives responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /places", () => {
	cy.request({ url: "/places", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /places responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /places responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /persons", () => {
	cy.request({ url: "/persons", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /persons responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /persons responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /institutions", () => {
	cy.request({ url: "/institutions", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /institutions responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /institutions responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /studies", () => {
	cy.request({ url: "/studies", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /studies responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /studies responded with ${res.status}`).to.not.equal(405);
	});
});

// Status-code-only checks miss a "200 OK but never templated" regression
// (controller.xql#3b2436c: local:view()'s <view>/<error-handler> built via
// a helper function landed in no namespace instead of exist's dispatch
// namespace, so the view step was silently skipped and the route served
// its raw, unrendered .html source - still 200, just never reached
// view.xql). Asserting </html> catches that class of bug: the raw source
// files are XML fragments with no <html>/<head>, only the fully templated
// page has one.
//
// `timeout: 45000` below (here and on the other known-slower routes further
// down) used to read `responseTimeout: 45000` - not a real cy.request()
// option (Cypress's own key is `timeout`, see cypress.d.ts's
// RequestOptions/Timeoutable), so every one of these calls was silently
// still bound by Cypress's 30s default the whole time.
// @see https://github.com/BetaMasaheft/BetMasWeb/issues/144
it("GET /decorations", () => {
	cy.request({ url: "/decorations", method: "GET", failOnStatusCode: false, timeout: 45000 }).then((res) => {
		expect(res.status, `GET /decorations responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /decorations responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /titles", () => {
	cy.request({ url: "/titles", method: "GET", failOnStatusCode: false, timeout: 45000 }).then((res) => {
		expect(res.status, `GET /titles responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /titles responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

// Regression #45: lists:SearchTitles used to throw XPTY0004 whenever
// limit-mss was set - the range-index optimizer can't handle a
// zero-cardinality key sequence (here, an empty limit-work).
it("GET /titles?limit-mss={id} does not error (regression #45)", () => {
	cy.request({
		url: "/titles?limit-mss=BAVet1&typeval=all",
		method: "GET",
		failOnStatusCode: false,
		timeout: 45000,
	}).then((res) => {
		expect(res.status, `GET /titles?limit-mss=BAVet1 responded with ${res.status}`).to.eq(200);
		expect(res.body, "response should not contain an XPTY0004 error").to.not.include("XPTY0004");
	});
});

// Regression #45: limit-work compared the bare @xml:id against t:title/@ref,
// which stores the full canonical URL - the eq comparison silently matched
// nothing (200 OK, 0 hits) instead of erroring, so it read as "working".
// Separately, once that's fixed, a work referenced by more than one
// manuscript hits a second bug: @corresp eq <many-item sequence> is a plain
// XPath cardinality violation (LIT1560Gospel matches 95 manuscripts here).
it("GET /titles?limit-work={id} does not silently drop or error on a multi-manuscript work (regression #45)", () => {
	cy.request({
		url: "/titles?limit-work=LIT1560Gospel&typeval=all",
		method: "GET",
		failOnStatusCode: false,
		timeout: 45000,
	}).then((res) => {
		expect(res.status, `GET /titles?limit-work=LIT1560Gospel responded with ${res.status}`).to.eq(200);
		expect(res.body, "response should not contain an XPTY0004 error").to.not.include("XPTY0004");
		expect(res.body, "hit-count should not be 0").to.not.match(/id="hit-count">0</);
	});
});

it("GET /paratexts", () => {
	cy.request({ url: "/paratexts", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /paratexts responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /paratexts responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /calendar", () => {
	cy.request({ url: "/calendar", method: "GET", failOnStatusCode: false, timeout: 45000 }).then((res) => {
		expect(res.status, `GET /calendar responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /calendar responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /bindings", () => {
	cy.request({ url: "/bindings", method: "GET", failOnStatusCode: false, timeout: 45000 }).then((res) => {
		expect(res.status, `GET /bindings responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /bindings responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /xpath", () => {
	cy.request({ url: "/xpath", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /xpath responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /xpath responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /sparql", () => {
	cy.request({ url: "/sparql", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /sparql responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /sparql responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /bibliography", () => {
	cy.request({ url: "/bibliography", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /bibliography responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /bibliography responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /additions", () => {
	cy.request({ url: "/additions", method: "GET", failOnStatusCode: false, timeout: 45000 }).then((res) => {
		expect(res.status, `GET /additions responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /additions responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /IndexPlaces", () => {
	cy.request({ url: "/IndexPlaces", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /IndexPlaces responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /IndexPlaces responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /IndexPersons", () => {
	cy.request({ url: "/IndexPersons", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /IndexPersons responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /IndexPersons responded with ${res.status}`).to.not.equal(405);
		expect(res.body, "response should be a fully templated page").to.include("</html>");
	});
});

it("GET /{idWithPassage} (as /LIT1367Exodus_ED_a.xml)", () => {
	cy.request({ url: "/LIT1367Exodus_ED_a.xml", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /LIT1367Exodus_ED_a.xml responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /LIT1367Exodus_ED_a.xml responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /", () => {
	cy.request({ url: "/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET / responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET / responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /manuscripts/", () => {
	cy.request({ url: "/manuscripts/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /works/", () => {
	cy.request({ url: "/works/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /works/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /works/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /narratives/", () => {
	cy.request({ url: "/narratives/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /narratives/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /narratives/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /places/", () => {
	cy.request({ url: "/places/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /places/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /places/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /persons/", () => {
	cy.request({ url: "/persons/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /persons/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /persons/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /institutions/", () => {
	cy.request({ url: "/institutions/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /institutions/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /institutions/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /studies/", () => {
	cy.request({ url: "/studies/", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /studies/ responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /studies/ responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /{collection}/{id}/time (as /manuscripts/BAVet1/time)", () => {
	cy.request({ url: "/manuscripts/BAVet1/time", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /manuscripts/BAVet1/time responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /manuscripts/BAVet1/time responded with ${res.status}`).to.not.equal(405);
	});
});

// Skipped: "test" isn't a real /morpho subpath (405, correctly). The real
// keywords aren't a fix either - e.g. paradigm 500s on any input, a
// pre-existing bug in the parser package. BetMas#128
it.skip("GET /morpho/{subpath} (as /morpho/test)", () => {
	cy.request({ url: "/morpho/test", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /morpho/test responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /morpho/test responded with ${res.status}`).to.not.equal(405);
	});
});

// Dillmann (gez-en) is nginx-owned at /Dillmann/ → /apps/gez-en/. Without
// nginx, a path containing "Dillmann" used to RestXQ-forward and 405; that
// leftover is gone (BetMasWeb#336), so Web fall-through must not 405/500.
it("GET /Dillmann/{path} (as /Dillmann/test)", () => {
	cy.request({ url: "/Dillmann/test", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /Dillmann/test responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /Dillmann/test responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /{id}.pdf (as /BAVet1.pdf)", () => {
	cy.request({ url: "/BAVet1.pdf", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /BAVet1.pdf responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /BAVet1.pdf responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /{id}/time (as /BAVet1/time)", () => {
	cy.request({ url: "/BAVet1/time", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /BAVet1/time responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /BAVet1/time responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /{path}.html (as /test.html)", () => {
	cy.request({ url: "/test.html", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /test.html responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /test.html responded with ${res.status}`).to.not.equal(405);
	});
});

it("GET /openapi/{file}.json (as /openapi/test.json)", () => {
	cy.request({ url: "/openapi/test.json", method: "GET", failOnStatusCode: false }).then((res) => {
		expect(res.status, `GET /openapi/test.json responded with ${res.status}`).to.not.equal(500);
		expect(res.status, `GET /openapi/test.json responded with ${res.status}`).to.not.equal(405);
	});
});
