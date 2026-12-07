# Audit habits

The general catalogue, which the audit skill ships: one row per habit, in the order that `/audit list` prints.
Each habit's entry is `habits/<id>.md` next to this file.
A project adds habits of its own in its settings for the skill, and what it counts as not one of these.
Rows run from the shape of the code through its cost and the reporting of errors to tests; the Group column says which, and the audit of an issue or a change gives each group one subtask.
The Issue column says whether a habit bears on a request, and so whether an issue's audit includes it.
Habits that a check now enforces instead are in `checks.md`.

| ID | Habit | What the assistant does | Known as | Group | Issue |
|---|---|---|---|---|---|
| `layer` | Making a value fit with a layer in the middle | Adds machinery between where a value comes from and where it is used, to make it fit. | Middle Man | shape | yes |
| `shallow` | Adding a name without an abstraction | Wraps code in a function or module that adds a name but hides nothing. | Shallow module; Lazy Element | shape | yes |
| `unneeded` | Keeping and building on what nothing needs | Leaves code in place that no use needs, or builds on top of it. | YAGNI; Speculative Generality | shape | yes |
| `mechanism` | Building its own mechanism without looking for the one that exists | Builds a mechanism of its own for a job, without looking for one in the tool or the code base that does it already. | Duplicated Code; reinventing the wheel | shape | yes |
| `model` | Growing a data model one case at a time | Adds to a data model what each new case needs, instead of re-deriving its shape from all its cases. | Refactoring toward deeper insight; normalization | shape | yes |
| `boundary` | Shaping one package around another | Has a shared package serve one consumer, or a package know a peer from the inside. | Information leakage; special-general mixture | shape | yes |
| `implicit` | Leaning on a default in place of saying what the code needs | Leaves out what code needs whenever a default supplies it today. | Hyrum's law; explicit over implicit | shape | yes |
| `naming` | Naming against the code base's patterns and the glossary | Names a thing for the case at hand, departing from the glossary, the code base's patterns or what a call suggests. | Mysterious Name; ubiquitous language | shape | yes |
| `cost` | Leaving the cost of code to the sizes of its tests | Checks code at the sizes that a test makes, without asking how its cost grows with the input. | Accidentally quadratic | cost | no |
| `carry-on` | Carrying on without what failed | Catches a failure, reports it where nobody who uses the result looks, and carries on without what failed. | Error hiding, against fail fast | errors | yes |
| `fault` | Reporting a fault as a refusal | Reports a caught fault of code as a refusal, a sentence for whoever asked, and drops the error with its stack. | Bugs versus recoverable errors | errors | yes |
| `reason` | Refusing without saying why | Has a check answer only yes or no, so that the refusal does not say why. | Boolean blindness | errors | yes |
| `records` | Writing a message for the user from the code's records | Builds a message for the user from the code's records, one line per record, named by ID. | Speak the user's language | errors | yes |
| `test-only` | Putting what tests need in the code that production runs | Adds an option, a branch or a helper that only tests need to the code that production runs. | Test Logic in Production | tests | yes |
| `upstream` | Asserting on what another package supplies | Has a test assert on everything that another package's fixtures hold, not only on what the code under test adds. | Fragile Test (data sensitivity) | tests | no |
