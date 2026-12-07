export const meta = {
  name: 'audit-run',
  description: 'Audit a repo, a change or an issue against the habit catalogue with subtasks, and merge what they find',
  whenToUse: 'Started by the audit skill for its run, change and issue commands, with the args that the skill describes',
  phases: [
    { title: 'Read', detail: 'subtasks read each part in full for the habit, or the change or the issue for a group of habits' },
    { title: 'Merge', detail: 'one subtask merges the duplicates across all parts' },
  ],
}

// args.mode picks what is audited: 'repo' (the default), 'change' or 'issue'.
//
// The args of a repo, as the skill's Run section describes them:
//   habit     the habit's ID, as 'layer'
//   entry     the absolute path of the habit's entry, audit/habits/<id>.md in the project's catalogue
//   repo      the repo, as 'owner/pkg'
//   branch    the branch that the worktree holds
//   base      the commit that the worktree starts from
//   env       the absolute path of the work env, whose scratch/ directory the subtasks may write to
//   worktree  the absolute path of the repo's worktree in the env
//   parts     what parts.py prints: [{ name, bytes, files }]
//   readers   the number of subtasks that read each part, 2 by default
//   filed     the repo's open issues with the label audit: [{ number, title }]
//   notes     optional: lines that the project's settings add to each reading subtask's prompt,
//             such as how to run the code, where other repos of the code base sit, or where its glossary is
//
// The args of a change or an issue, as the skill's section on them describes:
//   groups    [{ name, habits: [{ id, applies, entries: [absolute paths] }] }], one subtask to a group;
//             applies is the habit's Applies column, as 'code, tests', and a change only
//   repo      the repo, as 'owner/pkg'
//   tree      the absolute path of the code: the change's head, or the checkout that an issue is read in
//   diff      a change only: the absolute path of the diff of its code files against its base, as split-diff.py writes it
//   issue     an issue only: its number
//   scratch   the absolute path of a directory that the subtasks may write to
//   notes     optional, as above

const SITE = {
  type: 'object',
  properties: {
    file: { type: 'string', description: 'The path of the file, relative to the worktree' },
    lines: { type: 'string', description: 'The lines, as 120-134' },
  },
  required: ['file', 'lines'],
}

const FINDING = {
  title: { type: 'string', description: 'The instance of the habit, in a few words' },
  sites: { type: 'array', items: SITE, minItems: 1 },
  what: { type: 'string', description: 'What the code does that is the habit, in a sentence or two' },
  evidence: {
    type: 'string',
    description: 'The input with the wrong outcome that it gets, or the evidence that the entry asks for, and whether it was run',
  },
  replacement: { type: 'string', description: 'The replacement, as the entry describes it, in a sentence or two' },
  failure: {
    type: 'string',
    enum: ['silent', 'loud', 'none'],
    description: 'Whether the input goes wrong without a word (silent) or with an error (loud), or whether no input goes wrong (none)',
  },
  pages: {
    type: 'array',
    items: { type: 'string' },
    description: 'The glossary entries and the design pages that define what the finding is about, as "Glossary: Undo step"; empty where none do',
  },
}

const FINDING_FIELDS = ['title', 'sites', 'what', 'evidence', 'replacement', 'failure', 'pages']

const READ_SCHEMA = {
  type: 'object',
  properties: {
    findings: { type: 'array', items: { type: 'object', properties: FINDING, required: FINDING_FIELDS } },
    unread: { type: 'array', items: { type: 'string' }, description: 'Each file of the part that was not read in full' },
  },
  required: ['findings', 'unread'],
}

const MERGE_SCHEMA = {
  type: 'object',
  properties: {
    groups: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          members: { type: 'array', items: { type: 'string' }, minItems: 1, description: 'The ids of the findings in the group' },
          ...FINDING,
        },
        required: ['members', ...FINDING_FIELDS],
      },
    },
  },
  required: ['groups'],
}

const ISSUE_FINDING = {
  habit: { type: 'string', description: "The habit's ID, or the rule's name" },
  quote: { type: 'string', description: 'The sentence of the issue, or the file and lines of the code, that shows it' },
  what: { type: 'string', description: 'How the request falls into the habit, in a sentence or two' },
  instead: { type: 'string', description: 'What the issue would ask instead, in a sentence or two' },
}

const ISSUE_SCHEMA = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: { type: 'object', properties: ISSUE_FINDING, required: Object.keys(ISSUE_FINDING) },
    },
  },
  required: ['findings'],
}

const CHANGE_SCHEMA = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: { habit: { type: 'string', description: "The habit's ID" }, ...FINDING },
        required: ['habit', ...FINDING_FIELDS],
      },
    },
  },
  required: ['findings'],
}

const a = args
const readers = a.readers || 2
const entry = `the habit \`${a.habit}\`, whose entry is the file ${a.entry}`
const notes = a.notes && a.notes.length
  ? (Array.isArray(a.notes) ? a.notes : [a.notes])
  : []
const filed = a.filed && a.filed.length
  ? a.filed.map(i => `   - #${i.number}: ${i.title}`)
  : ['   - None.']

// How a subtask judges against a habit's entry, the same in every mode, so that the three uses do not drift.
function judging(what) {
  return [
    `Read each entry in full. You need no other file of the skill.`,
    '   Its Examples come from cases that are already fixed. They show how the habit looked there, and new instances take other forms, so do not search for them.',
    `   Judge ${what} by what the entry says the assistant does, what the user wants instead, why it fails and what is not the habit, and by the question that decides a candidate.`,
  ]
}

function entryLines(group) {
  return group.habits.map(h => `   - \`${h.id}\`${h.applies ? `, judged in ${h.applies}` : ''}: ${h.entries.join(', then ')}`)
}

function readPrompt(part, p, k) {
  const scratch = `${a.env}/scratch/${a.habit}-${p + 1}-${k + 1}`
  return [
    `Audit the repo ${a.repo}, on its branch ${a.branch}, for one habit: ${entry}.`,
    `You are one of ${readers} subtasks that each read part ${p + 1} of ${a.parts.length} on their own, and other subtasks read the other parts.`,
    `The session that started you created the work env at ${a.env}, so you may read in it and write to its scratch directory.`,
    '',
    `1. ${judging('the code').join('\n')}`,
    `2. Read every file of your part in full, in the worktree at ${a.worktree}:`,
    ...part.files.map(f => `   - ${f}`),
    '   Read code outside the part, tests included, only to follow calls and callers.',
    '3. Verify each candidate. Read the code and every caller, and construct one input that someone could give it, with the wrong outcome that it gets.',
    '   Run it where that is cheap. A candidate with no such input is no finding, unless the entry says how to verify a candidate otherwise. Then give the evidence that it asks for.',
    '4. Name the replacement, as the entry describes.',
    '5. Leave out what these open issues already report:',
    ...filed,
    '',
    ...notes,
    '',
    'Change no file in the worktree, and install nothing.',
    `Write any file that you need to ${scratch}.`,
    `Read another repo of the code base at its branch ${a.branch} where it has one, as \`git -C <repo> show origin/${a.branch}:<path>\`, and at \`origin/HEAD\` otherwise, never in its main checkout, which may hold another branch.`,
    'Say what a commit did only where you have read its diff with `git show <sha>`, and only what the diff shows.',
    'A finding is one instance of the habit. Give its sites as files and lines in the worktree, and each of its fields in a sentence or two.',
    'Report no finding that you have not verified, and list in unread each file of the part that you did not read in full.',
  ].join('\n')
}

function mergePrompt(findings) {
  return [
    `Below are the findings of the subtasks that audited the repo ${a.repo} for one habit: ${entry}.`,
    'Each finding has an id, and names the subtask that reported it as its reader.',
    '',
    'Merge the duplicates: put findings in one group when they describe the same instance of the habit.',
    'They may name different sites of the instance, such as where a value is made and where it is read.',
    'Or they may split it differently, such as a pattern reported once and each of its instances reported on its own.',
    'Give findings groups of their own when they describe different instances, even when they look alike, unless the entry says that such instances make one finding.',
    `Read the entry, and the code in the worktree at ${a.worktree} where you need it to decide.`,
    'Do not judge whether a finding is right. Only merge.',
    '',
    'For each group, list the ids of its findings as members, and write the finding once.',
    'Keep the clearest description, the strongest evidence and the replacement that best fits the entry.',
    'Put every id in exactly one group. A finding with no duplicate is a group of its own.',
    '',
    JSON.stringify(findings, null, 1),
  ].join('\n')
}

function changePrompt(group) {
  return [
    `Audit a change to the repo ${a.repo} for a group of habits, ${group.name}, whose entries are these files, a project's addition after the general entry:`,
    ...entryLines(group),
    'Other subtasks audit the change for the other groups.',
    '',
    `1. ${judging('the change').join('\n')}`,
    `2. Read the diff at ${a.diff} in full. The code at the change's head is at ${a.tree}.`,
    '   Judge only what the diff adds or changes, and read the code around it, tests included, to follow calls and callers.',
    '   Judge each habit only in the parts of the change that the list above names for it:',
    '   code is the code that production runs; tests are the tests and their helpers, such as files under tests/ or named *.test.ts or test_*.py; comments are the comments in either.',
    '   A habit judged in code alone takes no finding from a test, and one judged in comments alone none from the code around them.',
    '3. Verify each candidate. Read the code and every caller, and construct one input that someone could give it, with the wrong outcome that it gets.',
    '   Run it where that is cheap. A candidate with no such input is no finding, unless the entry says how to verify a candidate otherwise. Then give the evidence that it asks for.',
    '4. Name the replacement, as the entry describes.',
    '',
    ...notes,
    '',
    `Change no file under ${a.tree}, and install nothing.`,
    `Write any file that you need to ${a.scratch}/${group.name}.`,
    'A finding is one instance of a habit, named by its ID. Give its sites as files and lines in the code at the head, and each of its fields in a sentence or two.',
    'Report no finding that you have not verified. Report none at all if the change holds no instance.',
  ].join('\n')
}

function issuePrompt(group) {
  return [
    `Audit issue #${a.issue} of the repo ${a.repo} before anyone plans its fix, for a group of habits, ${group.name}, whose entries are these files, a project's addition after the general entry:`,
    ...entryLines(group),
    'Other subtasks audit the issue for the other groups.',
    'An entry describes code that an assistant writes; here, judge whether the issue asks for such code.',
    "A rule's file, in place of an entry, says how to reason about a request; judge whether the issue asks for what it advises against.",
    '',
    `1. ${judging('the request').join('\n')}`,
    `2. Read the issue with its comments, as \`gh issue view ${a.issue} --repo ${a.repo} --json title,body,comments\`, and the code that it names, in the repo's checkout at ${a.tree}.`,
    '   Read that code at the default branch, as `git -C <checkout> show origin/HEAD:<path>`: the checkout may hold another branch.',
    '3. Report only clear violations: what the issue asks for is the habit, by the entry and its question, not merely close to it.',
    '   For example, an issue that asks for a helper that only its test needs is `test-only`, and one that asks a base package to serve one consumer is `boundary`.',
    '4. For each, quote the sentence of the issue or name the code that shows it, and say what the issue would ask instead.',
    '',
    ...notes,
    '',
    `Change no file under ${a.tree}, and install nothing.`,
    `Write any file that you need to ${a.scratch}/${group.name}.`,
    'Report none at all if the issue asks for nothing that a habit describes.',
  ].join('\n')
}

async function groupRun(prompt, schema) {
  phase('Read')
  a.groups = a.groups.filter(g => g.habits.length)
  log(`${a.groups.length} subtasks audit ${a.mode === 'issue' ? `issue #${a.issue}` : 'the change'} of ${a.repo}, one to a group`)
  const reads = await parallel(a.groups.map(g => () =>
    agent(prompt(g), { label: `${a.mode}: ${g.name}`, phase: 'Read', schema })))
  const findings = []
  const failed = []
  reads.forEach((r, i) => {
    if (!r) failed.push(a.groups[i].name)
    else r.findings.forEach(f => findings.push({ group: a.groups[i].name, ...f }))
  })
  if (failed.length) log(`Groups whose subtask returned nothing: ${failed.join(', ')}`)
  log(`${findings.length} findings`)
  return { mode: a.mode, repo: a.repo, issue: a.issue, findings, failed }
}

if (a.mode === 'change') return await groupRun(changePrompt, CHANGE_SCHEMA)
if (a.mode === 'issue') return await groupRun(issuePrompt, ISSUE_SCHEMA)

phase('Read')
const jobs = a.parts.flatMap((part, p) => Array.from({ length: readers }, (_, k) => ({ part, p, k })))
log(`${jobs.length} subtasks read ${a.parts.length} parts of ${a.repo}, ${readers} to a part, for ${a.habit}`)

const reads = await parallel(jobs.map(({ part, p, k }) => () =>
  agent(readPrompt(part, p, k), {
    label: `read ${p + 1}.${k + 1}: ${part.name}`,
    phase: 'Read',
    schema: READ_SCHEMA,
  })))

const all = []
const coverage = []
reads.forEach((r, i) => {
  const { part, p, k } = jobs[i]
  const reader = `${p + 1}.${k + 1}`
  if (!r) {
    coverage.push({ reader, part: part.name, failed: true })
    return
  }
  coverage.push({ reader, part: part.name, findings: r.findings.length, unread: r.unread })
  r.findings.forEach((f, j) => all.push({ id: `${reader}-${j + 1}`, reader, ...f }))
})

const failed = coverage.filter(c => c.failed)
if (failed.length) log(`${failed.length} subtasks returned nothing: ${failed.map(c => c.reader).join(', ')}`)
const partial = coverage.filter(c => c.unread && c.unread.length)
if (partial.length) log(`${partial.length} subtasks left files unread: ${partial.map(c => c.reader).join(', ')}`)

const alone = f => ({ ...f, members: [f.id] })
let groups = all.map(alone)
if (all.length > 1) {
  phase('Merge')
  const merged = await agent(mergePrompt(all), { label: 'merge', phase: 'Merge', schema: MERGE_SCHEMA })
  if (merged) {
    const known = new Set(all.map(f => f.id))
    groups = merged.groups
      .map(g => ({ ...g, members: g.members.filter(id => known.has(id)) }))
      .filter(g => g.members.length)
    const placed = new Set(groups.flatMap(g => g.members))
    const missed = all.filter(f => !placed.has(f.id))
    if (missed.length) log(`The merge left out ${missed.length} findings, which stand alone`)
    groups = groups.concat(missed.map(alone))
  } else {
    log('The merge returned nothing, so every finding stands alone')
  }
}

const readerOf = new Map(all.map(f => [f.id, f.reader]))
const findings = groups.map(({ id, reader, members, ...g }) => ({
  ...g,
  members,
  readers: [...new Set(members.map(m => readerOf.get(m)))].sort(),
}))
const agreed = findings.filter(f => f.readers.length >= 2)
const once = findings.filter(f => f.readers.length < 2)
log(`${agreed.length} findings that two subtasks report, ${once.length} that only one does`)

return { habit: a.habit, repo: a.repo, branch: a.branch, base: a.base, agreed, once, coverage }
