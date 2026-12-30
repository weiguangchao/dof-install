import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  SUMMARY_INSTRUCTIONS,
  assembleNotes,
  buildSummaryInput,
  completionsUrl,
  countContributors,
  formatSummary,
  readHighlightsResponse,
  releaseEntries,
  releaseHeader,
  summarize,
  summarizeEntries,
} from "../scripts/release-notes.mjs";

const pullRequest = (title, login = "dev", extra = {}) => ({
  title,
  body: "",
  additions: 1,
  deletions: 0,
  changedFiles: 1,
  author: { __typename: "User", login, name: null },
  ...extra,
});

const chatResponse = (content, finishReason = "stop", usage = null) => ({
  choices: [{ finish_reason: finishReason, message: { content } }],
  ...(usage ? { usage } : {}),
});

const highlightReply = (commits) =>
  Response.json(
    chatResponse(
      JSON.stringify({
        highlights: [{ label: "A", detail: "B.", commits }],
      })
    )
  );

const emptyReply = () =>
  Promise.resolve(Response.json(chatResponse('{"highlights":[]}')));

describe("release notes", () => {
  it("names merge commits and squash commits by their pull request title", () => {
    const entries = releaseEntries(
      [
        {
          sha: "aaaaaaa1",
          subject: "Merge pull request #7 from dev/branch",
          authorName: "Dev",
        },
        {
          sha: "bbbbbbb2",
          subject: "fix(install): old title (#8)",
          authorName: "Dev",
        },
        { sha: "ccccccc3", subject: "chore: direct push", authorName: "Dev" },
      ],
      new Map([
        [7, pullRequest("feat(install): support offline setup")],
        [8, pullRequest("fix(install): verify downloads before unpack (#8)")],
      ])
    );
    assert.deepEqual(
      entries.map(({ subject }) => subject),
      [
        "feat(install): support offline setup (#7)",
        "fix(install): verify downloads before unpack (#8)",
        "chore: direct push",
      ]
    );
  });

  it("counts pull request authors and direct pushers without bots or duplicates", () => {
    const entries = releaseEntries(
      [
        { sha: "1", subject: "a (#1)", authorName: "Dev Name" },
        { sha: "2", subject: "b (#2)", authorName: "bot" },
        { sha: "3", subject: "c", authorName: "Dev Name" },
        { sha: "4", subject: "d", authorName: "Other" },
      ],
      new Map([
        [1, pullRequest("a", "dev")],
        [
          2,
          pullRequest("b", "renovate", {
            author: { __typename: "Bot", login: "renovate" },
          }),
        ],
      ])
    );
    assert.equal(countContributors(entries), 2);
  });

  it("numbers user-facing entries by 1-based position with trimmed pull request prose", () => {
    const entries = releaseEntries(
      [
        { sha: "1", subject: "feat: a (#1)", authorName: "Dev" },
        { sha: "fedcba98", subject: "fix(ci): c", authorName: "Dev" },
        { sha: "abcdef12", subject: "chore: b", authorName: "Dev" },
      ],
      new Map([
        [
          1,
          pullRequest("feat: a", "dev", {
            body: "Why it matters.\n\n![shot](x.png)\n## Verification\nbash tests/installer.sh",
          }),
        ],
      ])
    );
    assert.equal(
      buildSummaryInput(entries),
      "[1] feat: a (#1) [+1 -0, 1 files]\n  > Why it matters.\n[3] chore: b"
    );
  });

  it("builds the chat completions URL from a base URL", () => {
    assert.equal(
      completionsUrl("https://api.openai.com/v1"),
      "https://api.openai.com/v1/chat/completions"
    );
    assert.equal(
      completionsUrl("https://proxy.example.com/v1/// "),
      "https://proxy.example.com/v1/chat/completions"
    );
  });

  it("reads valid highlights from a completed chat completions response", () => {
    const highlights = readHighlightsResponse(
      chatResponse(
        JSON.stringify({
          highlights: [
            {
              label: "Offline setup ",
              detail: " Install directly from local packages without GitHub. ",
              commits: [1],
            },
            {
              label: "Multi-region deployment",
              detail: "Run isolated databases for each server group.",
              commits: [2, 3],
            },
          ],
        })
      )
    );
    assert.deepEqual(highlights, [
      {
        label: "Offline setup",
        detail: "Install directly from local packages without GitHub.",
        commits: [1],
      },
      {
        label: "Multi-region deployment",
        detail: "Run isolated databases for each server group.",
        commits: [2, 3],
      },
    ]);
  });

  it("rejects incomplete, malformed, or unsafe chat completions responses", () => {
    const validBody = JSON.stringify({
      highlights: [{ label: "A", detail: "B", commits: [1] }],
    });
    assert.equal(
      readHighlightsResponse(chatResponse(validBody, "length")),
      null
    );
    assert.equal(readHighlightsResponse(chatResponse("not json")), null);
    assert.equal(readHighlightsResponse(chatResponse(JSON.stringify({}))), null);
    assert.equal(
      readHighlightsResponse(
        chatResponse(
          JSON.stringify({
            highlights: [{ label: "A", detail: "B", commits: [] }],
          })
        )
      ),
      null
    );
    assert.equal(
      readHighlightsResponse(
        chatResponse(
          JSON.stringify({
            highlights: [{ label: "A", detail: "B", commits: ["#1"] }],
          })
        )
      ),
      null
    );
    assert.equal(
      readHighlightsResponse(
        chatResponse(
          JSON.stringify({
            highlights: [{ label: "<script>", detail: "B", commits: [1] }],
          })
        )
      ),
      null
    );
  });

  it("calls the OpenAI-compatible chat completions API with JSON mode", async () => {
    const payload = chatResponse(
      JSON.stringify({
        highlights: [
          {
            label: "Offline setup",
            detail: "Install directly from local packages without GitHub.",
            commits: [1],
          },
        ],
      }),
      "stop",
      { prompt_tokens: 120, completion_tokens: 30 }
    );
    const calls = [];
    const fetchMock = async (url, init) => {
      calls.push([url, init]);
      return {
        ok: true,
        json: async () => payload,
      };
    };

    const result = await summarize(
      "[1] feat(install): support offline setup (#12)",
      {
        baseUrl: "https://api.example.com/v1/",
        apiKey: "sk-test-key",
        model: "gpt-4o-mini",
      },
      fetchMock
    );
    assert.deepEqual(result, [
      {
        label: "Offline setup",
        detail: "Install directly from local packages without GitHub.",
        commits: [1],
      },
    ]);
    assert.equal(calls.length, 1);
    const [[url, init]] = calls;
    assert.deepEqual(
      {
        url,
        method: init.method,
        headers: init.headers,
        body: JSON.parse(init.body),
      },
      {
        url: "https://api.example.com/v1/chat/completions",
        method: "POST",
        headers: {
          Authorization: "Bearer sk-test-key",
          "Content-Type": "application/json",
        },
        body: {
          model: "gpt-4o-mini",
          response_format: { type: "json_object" },
          messages: [
            { role: "system", content: SUMMARY_INSTRUCTIONS },
            {
              role: "user",
              content:
                "Choose highlights as JSON from these commits:\n[1] feat(install): support offline setup (#12)",
            },
          ],
        },
      }
    );
  });

  it("throws on missing API config or non-OK HTTP responses", async () => {
    await assert.rejects(
      summarize("[1] feat: a", { baseUrl: "", apiKey: "k", model: "m" }),
      /OPENAI_BASE_URL/
    );
    const fetchMock = async () => ({
      ok: false,
      status: 401,
      statusText: "Unauthorized",
      text: async () => "invalid key",
    });
    await assert.rejects(
      summarize(
        "[1] feat: a",
        { baseUrl: "https://api.example.com/v1", apiKey: "bad", model: "m" },
        fetchMock
      ),
      /401 Unauthorized: invalid key/
    );
  });

  it("retries failed or unusable summaries and throws once attempts run out", async () => {
    const entries = [{ sha: "a", subject: "feat: a", authorName: "dev" }];
    const config = {
      baseUrl: "https://api.example.com/v1",
      apiKey: "k",
      model: "m",
    };
    const replies = [
      new Response("busy", { status: 503 }),
      highlightReply(["[1]"]),
      highlightReply([1]),
    ];
    const recovering = () => Promise.resolve(replies.shift());
    const summary = await summarizeEntries(entries, config, recovering, 0);
    assert.equal(summary, "- **A.** B.");
    assert.equal(replies.length, 0);

    let calls = 0;
    const failing = () => {
      calls += 1;
      return Promise.resolve(highlightReply([99]));
    };
    await assert.rejects(
      summarizeEntries(entries, config, failing, 0),
      /unusable highlights/
    );
    assert.equal(calls, 3);
  });

  it("accepts an empty selection for later releases but not the first", async () => {
    const entries = [{ sha: "a", subject: "feat: a", authorName: "dev" }];
    const config = {
      baseUrl: "https://api.example.com/v1",
      apiKey: "k",
      model: "m",
    };
    const later = await summarizeEntries(entries, config, emptyReply, 0);
    assert.equal(later, "");
    await assert.rejects(
      summarizeEntries(
        entries,
        { ...config, firstRelease: true },
        emptyReply,
        0
      ),
      /unusable highlights/
    );
  });

  it("tells the model when there is no earlier version", async () => {
    const prompts = [];
    const fetchMock = (_url, init) => {
      prompts.push(init.body);
      return Promise.resolve(Response.json(chatResponse('{"highlights":[]}')));
    };
    const config = {
      baseUrl: "https://api.example.com/v1",
      apiKey: "k",
      model: "m",
    };
    await summarize(
      "[1] feat: a",
      { ...config, firstRelease: true },
      fetchMock
    );
    await summarize("[1] feat: a", config, fetchMock);
    assert.match(prompts[0], /This is the first release/);
    assert.doesNotMatch(prompts[1], /This is the first release/);
  });

  it("formats highlights and counts uncovered fixes and performance work", () => {
    const entries = [
      "feat: a",
      "perf: b",
      "fix: c",
      "fix(install): d",
      "chore: e",
      "fix(skills,ci): f",
      "fix(ci,install): g",
    ].map((subject) => ({ subject }));
    const highlights = [
      {
        label: "Offline setup.",
        detail: "Install directly from local packages.",
        commits: [1],
      },
      {
        label: "Faster startup",
        detail: "Skip full PVF export on channel 1.",
        commits: [2],
      },
    ];
    assert.equal(
      formatSummary(entries, highlights),
      "- **Offline setup.** Install directly from local packages.\n- **Faster startup.** Skip full PVF export on channel 1.\n\n### Plus 3 more bug fixes."
    );
    assert.equal(
      formatSummary(entries, []),
      "**4 bug fixes and performance improvements.**"
    );
    assert.equal(
      formatSummary([{ subject: "perf: a" }], []),
      "**1 performance improvement.**"
    );
    assert.equal(formatSummary([{ subject: "chore: docs" }], []), "");
  });

  it("caps highlights at seven and returns null when citing unknown or internal commits", () => {
    const entries = [
      { subject: "feat: a" },
      { subject: "fix(ci): internal" },
    ];
    assert.equal(
      formatSummary(entries, [{ label: "A", detail: "B", commits: [99] }]),
      null
    );
    assert.equal(
      formatSummary(entries, [{ label: "A", detail: "B", commits: [2] }]),
      null
    );
    const eight = Array.from({ length: 8 }, (_, index) => ({
      label: `Item ${index + 1}`,
      detail: "Detail.",
      commits: [1],
    }));
    const formatted = formatSummary(entries, eight);
    assert.equal(formatted.split("\n").length, 7);
  });

  it("puts the header first and folds the full changelog", () => {
    assert.equal(
      releaseHeader("v0.1.0", 21, 1),
      "**v0.1.0** · 21 changes from 1 contributor"
    );
    assert.equal(
      assembleNotes("**v0.1.0**", "- **A.** B", "## What's Changed\n"),
      "**v0.1.0**\n\n- **A.** B\n\n<details>\n<summary>Full changelog</summary>\n\n## What's Changed\n\n</details>\n"
    );
  });
});
