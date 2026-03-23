# Context Hint Generation — Design Document

## What this solves

Claude Code sessions are identified by UUIDs. The session picker shows a list of sessions, but without hints, the user has no idea what each session contains. Context hints are short keyword tags (1-3 words) auto-generated from the session's conversation history, displayed in the picker to help the user identify the right session at a glance.

Good hints: `Pragma`, `XPile`, `GitHub`, `picker`, `UniLogic`
Bad hints: `messages`, `span`, `exit`, `bdodghc0s`, `task`

## The final algorithm (v0.1)

**TF-IDF with a ~1100-word stop list, first-message weighting, capitalization boost, and minimum-occurrence threshold.**

### How it works

1. **Sample the session** — Read the first 50 and last 30 lines of the JSONL file. This captures the opening intent and recent work without reading the entire (potentially huge) file.

2. **Extract user message text** — Parse each JSONL line. Only `type: "user"` entries with `message.content` of type `text` are used. Assistant messages, tool results, and system messages are ignored.

3. **Weight early messages** — The first 3 user messages get 4x weight. These almost always state the session's purpose ("fix the XPile compiler", "let's work on the website"). Later messages get 1x.

4. **Tokenize** — Extract words matching `\b[A-Za-z][A-Za-z0-9]{2,}\b`. Words must start with a letter and be at least 3 characters.

5. **Filter**:
   - **Stop list** (~1100 words): ISO 639 English stop words (700+), dev/OS terms (~200), dev conversation words (~200). See "The stop list" section below.
   - **Digit filter**: Any word containing a digit is rejected. This catches hash fragments, token IDs, and version numbers that are never useful as hints.
   - **Short lowercase filter**: Words under 4 characters are rejected unless they start with a capital letter (allowing acronyms like "IDE", "GUI", "API").
   - **Username filter**: The current OS username is dynamically added to the stop list.

6. **Minimum occurrence** — A word must appear at least twice (raw count, before weighting) in the sampled text. This kills one-off incidental mentions.

7. **Cross-session IDF** — Before generating hints, the picker quick-scans all sessions (20 lines each) to build a word-presence map: which words appear in which sessions. Words that appear in many sessions get low IDF scores. Words unique to one session get high IDF scores.
   - Formula: `IDF = log((total_sessions + 1) / (sessions_with_word + 0.5))`

8. **Capitalization boost** — Words whose best display form starts with an uppercase letter get 2x score. This surfaces proper nouns (project names, tool names) over generic terms.

9. **Final score** — `score = TF * IDF * cap_boost`. Top 3 by score become the hints.

### When hints regenerate

Each hint entry stores a `generated` ISO timestamp. On picker startup, each session's `LastWriteTime` is compared against `generated`. If the session was modified after hints were generated, hints regenerate for that session. Manual hints (set via `claude-alias hint`) are flagged `manual: true` and never auto-regenerated.

---

## What we tried and why it failed

### Iteration 1: Naive word frequency

**Approach**: Count word frequency in user messages. Take the top 3 most frequent words. Hand-rolled stop list of ~120 common English words.

**Results**: `Users`, `azt12`, `cmd`, `release`, `fixes`, `messages`

**Why it failed**: The stop list was far too small. OS path components (`Users`, `azt12`), generic dev terms (`cmd`, `fixes`), and common conversation words (`messages`) all survived filtering. Pure frequency counting with a small stop list produces garbage on short, noisy chat text.

### Iteration 2: Word frequency + path mining + expanded stop list

**Approach**: Extract words from user messages AND mine file paths from raw JSONL lines for project/folder names. Expanded the hand-rolled stop list to ~200 words. Added first-message weighting (4x) and capitalization boost (1.5x).

**Results**: `Web-Content`, `videos`, `span`, `env`, `usr`, `Shelved`

**Why it failed**: Still not enough stop words. HTML tags (`span`, `div`), Unix terms (`env`, `usr`), and folder names from the user's file structure (`Shelved`, `Web-Content`) all leaked through. The path mining was extracting too many parent directory names that weren't meaningful. The fundamental problem: hand-rolling stop lists is whack-a-mole.

### Iteration 3: TF-IDF cross-session scoring + larger stop list

**Approach**: Added cross-session IDF — words appearing in many sessions get penalized. Expanded stop list to ~300 words covering dev terms, OS paths, tool names.

**Results**: `span`, `UniLogic-site`, `div`, `stdout`, `task`, `notification`

**Why it failed**: IDF helped (some cross-session noise got killed) but couldn't handle words that are generic yet happen to appear in only one session. `stdout`, `task`, `notification` are meaningless as hints even though they're session-unique. HTML tags (`span`, `div`) still leaked through because they only appeared in the website session. The stop list still had major gaps.

### Iteration 4: RAKE algorithm (Rapid Automatic Keyword Extraction)

**Approach**: Implemented the RAKE algorithm from Rose et al. (2010). RAKE uses stop words as delimiters to split text into candidate phrases, then scores phrases using `degree(w)/freq(w)` — words that co-occur in longer phrases score higher. Used the 179-word NLTK stop list as delimiters. Combined with cross-session IDF.

**Results**: `overflows collides None`, `quotes quotes keys alongside`, `running local commands user`, `output file retrieve result`

**Why it failed catastrophically**: RAKE was designed for structured prose (academic papers, news articles) where the text between stop words forms coherent noun phrases. Chat messages are short, fragmented, and ungrammatical. The "phrases" extracted by RAKE were just random word sequences between stop words — completely meaningless. This was the worst iteration. RAKE is not suitable for conversational text.

**Lesson**: Don't assume an algorithm that works on documents will work on chat. The input characteristics are fundamentally different.

### Iteration 5: TF-IDF with ISO 639 stop list (700+ words)

**Approach**: Dropped RAKE entirely. Went back to single-word TF-IDF but replaced the hand-rolled stop list with the `stopwords-iso/stopwords-en` list (700+ words from multiple academic sources). Added dev/OS noise terms on top. Kept cross-session IDF, first-message weighting, and capitalization boost.

**Results**: `quotes`, `picker`, `alias`, `Agent`, `Start`, `RULES`, `Caveat`, `messages`, `Bye`, `task`, `status`, `notification`

**Why it failed partially**: Much better — project-relevant words started appearing (`picker`, `GitHub`, `GUI`, `UniLogic`). But "dev conversation" words (`task`, `status`, `notification`, `messages`, `Agent`) still leaked through. These are words common in any Claude Code session but not in the ISO English list or standard dev terms. Also, one-off incidental mentions (`Caveat`, `Bye`) ranked too high.

### Iteration 6 (final): Expanded dev conversation stop list + minimum occurrence + digit filter

**Approach**: Added ~200 "dev conversation" words to the stop list — words that appear in coding conversations but aren't standard English stop words (`task`, `status`, `notification`, `agent`, `messages`, `tools`, `callback`, `endpoint`, etc.). Added minimum raw occurrence threshold of 2 (word must appear at least twice). Added digit filter (any word containing a digit is rejected, catching hash fragments like `bdodghc0s`).

**Results**: `picker`, `GitHub`, `GUI`, `UniLogic`, `Clarity` — meaningful, distinctive, useful.

**Why it works**: The three-layer filtering catches different types of noise:
1. ISO stop list (700+) catches standard English noise
2. Dev conversation list (~200) catches coding-specific noise
3. Cross-session IDF catches context-specific noise (words common across this user's sessions)
4. Minimum occurrence kills one-off mentions
5. Digit filter kills hash/token fragments

---

## The stop list

The stop list has three tiers (~1100 words total):

| Tier | Count | Source | Catches |
|------|-------|--------|---------|
| ISO English | ~700 | stopwords-iso/stopwords-en | Articles, prepositions, pronouns, common verbs/nouns/adjectives |
| Dev/OS terms | ~200 | Hand-curated | File paths, HTML tags, CSS properties, shell commands, programming keywords, tool names |
| Dev conversation | ~200 | Hand-curated from observed noise | Words common in coding chat but not in English dictionaries: task, status, notification, agent, callback, endpoint, etc. |

The username (`$env:USERNAME`) is added dynamically at runtime.

## Known limitations

- **Short sessions** (< 5 user messages) may produce no hints or weak hints. The minimum-occurrence filter requires a word to appear twice, which may not happen in very brief sessions.
- **The stop list is English-only.** Non-English sessions will produce poor hints.
- **New noise words will surface.** The dev conversation tier will need periodic expansion as new patterns emerge. This is inherently whack-a-mole but the three-tier approach limits it.
- **No phrase extraction.** All hints are single words. Multi-word project names like "Clarity IDE" require the user to set them manually via `claude-alias hint`.
- **IDF requires multiple sessions.** With only 1-2 sessions, IDF can't distinguish common from distinctive words. The stop list carries all the weight in this case.

## Future improvements

- **File path mining as primary signal**: The session JSONL contains tool_use blocks with file paths. The files being edited are the strongest signal for what a session is about. Extracting meaningful path segments (project name, immediate folder) could supplement or replace word-based extraction.
- **LLM-based summarization**: For users with local LLMs (Ollama), the session text could be fed to a small model with a prompt like "Give 3 keyword tags for this conversation." This would produce dramatically better results but adds a dependency and latency.
- **User feedback loop**: Let users upvote/downvote auto-generated hints in the picker. Use this to refine the stop list over time.
