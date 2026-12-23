import assert from "node:assert/strict";
import test from "node:test";
import {
  assembleNotes, buildSummaryInput, countContributors, formatSummary,
  readHighlightsResponse, releaseEntries, releaseHeader, summarize, summarizeEntries,
} from "../scripts/release-notes.mjs";

const highlight = { label: "Offline setup", detail: "Use local packages.", commits: [1] };
const response = (highlights, reason = "stop") => ({
  choices: [{ finish_reason: reason, message: { content: JSON.stringify({ highlights }) } }],
});
const config = { baseUrl: "https://example.invalid/v1/", model: "test", apiKey: "test" };

test("request JSON highlights through Chat Completions", async () => {
  const input = "[1] feat: support offline setup";
  const output = await summarize(input, config, async (url, init) => {
    assert.equal(url, "https://example.invalid/v1/chat/completions");
    assert.equal(init.method, "POST");
    assert.equal(init.headers.Authorization, "Bearer test");
    const body = JSON.parse(init.body);
    assert.equal(body.model, config.model);
    assert.deepEqual(body.response_format, { type: "json_object" });
    assert.match(body.messages[0].content, /dof-install/);
    assert.ok(body.messages[1].content.includes(input));
    return { ok: true, json: async () => response([highlight]) };
  });
  assert.deepEqual(output, [highlight]);
});

test("missing credentials, HTTP errors and incomplete answers cannot produce notes", async () => {
  await assert.rejects(summarize("test", {}), /OPENAI_API_KEY/);
  await assert.rejects(summarize("test", config, async () => ({ ok: false, status: 401 })), /401/);
  assert.equal(readHighlightsResponse(response([highlight], "length")), null);
  assert.equal(readHighlightsResponse(response([{ ...highlight, commits: ["1"] }])), null);
  assert.equal(readHighlightsResponse(response([{ ...highlight, label: "<details>" }])), null);
  assert.equal(readHighlightsResponse({ choices: [{ finish_reason: "stop", message: { content: "{" } }] }), null);
});

test("retry unusable answers, then fail once attempts run out", async () => {
  const entries = [{ subject: "feat: offline setup", authorName: "Alice" }];
  const reply = (commits) => ({ ok: true, json: async () => response([{ ...highlight, commits }]) });
  const replies = [{ ok: false, status: 503 }, reply(["[1]"]), reply([1])];
  const recovering = async () => replies.shift();
  assert.equal(await summarizeEntries(entries, config, recovering, 0), "- **Offline setup.** Use local packages.");
  assert.equal(replies.length, 0);
  let calls = 0;
  const failing = async () => {
    calls += 1;
    return reply([99]);
  };
  await assert.rejects(summarizeEntries(entries, config, failing, 0), /unusable highlights/);
  assert.equal(calls, 3);

  const empty = async () => ({ ok: true, json: async () => response([]) });
  assert.equal(await summarizeEntries(entries, config, empty, 0), "");
  await assert.rejects(
    summarizeEntries(entries, { ...config, firstRelease: true }, empty, 0),
    /unusable highlights/
  );
});

test("tell the model when there is no earlier version", async () => {
  const prompts = [];
  const fetchMock = async (_url, init) => {
    prompts.push(init.body);
    return { ok: true, json: async () => response([highlight]) };
  };
  await summarize("[1] feat: a", { ...config, firstRelease: true }, fetchMock);
  await summarize("[1] feat: a", config, fetchMock);
  assert.match(prompts[0], /This is the first release/);
  assert.doesNotMatch(prompts[1], /This is the first release/);
});

test("credit PR authors once, filter internal work, and count only uncovered fixes", () => {
  const entries = releaseEntries([
    { subject: "Merge pull request #2 from dev", authorName: "Alice" },
    { subject: "fix(ci): update runner", authorName: "bot[bot]" },
    { subject: "fix: retry downloads", authorName: "Alice" },
    { subject: "perf: faster validation", authorName: "Alice" },
  ], new Map([[2, {
    title: "feat: support offline setup", body: "Use local files.\n## Tests\nextra",
    author: { login: "alice", name: "Alice" }, additions: 2, deletions: 1, changedFiles: 1,
  }]]));
  const input = buildSummaryInput(entries);
  assert.match(input, /Use local files/);
  assert.doesNotMatch(input, /update runner|extra/);
  assert.equal(formatSummary(entries, [{ ...highlight, commits: [2] }]), null);
  assert.equal(formatSummary(entries, [{ ...highlight, commits: [5] }]), null);
  const summary = formatSummary(entries, [{ ...highlight, commits: [1, 4] }]);
  assert.equal(summary, "- **Offline setup.** Use local packages.\n\n### Plus 1 more bug fix.");
  const header = releaseHeader("v0.0.1", entries.length, countContributors(entries));
  assert.equal(header, "**v0.0.1** · 4 changes from 1 contributor");
  assert.ok(assembleNotes(header, summary, "history").endsWith(
    "<details>\n<summary>Full changelog</summary>\n\nhistory\n\n</details>\n"
  ));
});
