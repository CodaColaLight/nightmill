## Stories and bugs

- An agent only works on issues whose status is Ready (spec, or bug fix) or Approved (implementation), and, named
  by number, on a story at Spec, Spec review, In progress or Review to finish its own work, and on a bug at In progress or Review when the maintainer granted it one more run
  (**Picking an issue**).
- Every PR closes exactly one story or fixes one bug, except the earlier pull requests of a story delivered in
  several (below). `/spec` writes the spec for a Ready story, `/next`
  implements an Approved one, `/fix` fixes a bug, `/story` files a story, `/nightmill:bug` files a bug.
  `/nightmill:triage`, started by the maintainer, comments one recommendation on each Backlog item and changes nothing
  else; that comment is no work on the issue, and only the maintainer acts on it.
- **Bugs are not iterations**: no spec, milestone, iteration number or CHANGELOG entry. A failing test
  first, then the smallest fix of the cause. A fix that needs one of `escalation.storyTriggers` is a story.
- **A story only partly done**: file the rest as a new story under the same epic (`/story`), link both
  issues, say so in the PR, and let the PR close the old issue. Never leave a half-done issue open or
  tick criteria that were not met. This is for a story that ends partly done; an earlier pull request of a story
  delivered in several (below) leaves the issue open on purpose, is not a story partly done and files no new story.
- **A story in several pull requests**: a spec may list the pull requests of its story, in order, under
  `## Pull requests` (`scripts/parts.sh --spec` reads it); only the last one says `Closes #<issue>` and sets Review;
  every earlier one says `Part of #<issue>`, carries no closing keyword (close, closes, closed, fix, fixes, fixed,
  resolve, resolves, resolved) next to the issue number in its title, body or any commit message (GitHub closes on
  the keyword at the merge, in running prose too, such as "the next pull request closes #N"), is checked with
  `scripts/parts.sh --scan` before it opens, and leaves the story In progress. An issue closed after an earlier part
  is reopened by the maintainer (`gh issue reopen <n>`, then `/next <n>`; an archived board item is restored on the
  board first). For every pull request, by `/fix` or by hand: a closing keyword stands only next to the issue that
  pull request closes.
- **Spec first.** The spec is a PR of its own (docs only, auto-merged). Implementation starts only
  from Approved. A spec that needs changes stays in Spec review while it is revised.

