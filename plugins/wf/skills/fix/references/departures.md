# Going over the departures

Every PR goes through this after its review and before it is marked ready; go over the departures again whenever the user asks.

1. Compare the PR as it now stands with its issue, and with the design pages or the spec the issue builds on, if there are any.
   The implementation and the review can both have departed since `/pr` wrote the body: add what is missing to the body's list of departures, as `/pr` describes, and drop what no longer departs.
2. Drop those that need no discussion, such as a choice the issue or the pages all but make, and say which in a line.
3. Take the rest one at a time.
   Head each `Item i/n`, with `n` the number taken up, and give what the issue or the pages say, what the PR does and why, the alternative worth weighing and your recommendation, ending with one question.
4. Take up the next only once the user has answered, and apply what is agreed as you go.
5. Push what is agreed, and keep the body's list to the departures that stay.
   Once CI is green on that push, mark the PR ready with `gh pr ready "$PR"`.
