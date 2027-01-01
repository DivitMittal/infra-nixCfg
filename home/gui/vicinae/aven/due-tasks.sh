# @vicinae.schemaVersion 1
# @vicinae.title Due Tasks
# @vicinae.description Open Aven tasks that are overdue or due today, in every project.
# @vicinae.packageName Aven
# @vicinae.icon 📅
# @vicinae.mode fullOutput
# @vicinae.keywords ["aven", "todo", "overdue", "today"]

# `aven list --overdue` leaves out tasks due today.
aven list --open --all-projects --json | jq -r --arg today "$(date +%F)" '
  map(select(.due_on != "" and .due_on <= $today))
  | sort_by(.due_on)
  | if length == 0 then "Nothing is due."
    else .[] | "\(if .due_on == $today then "today     " else .due_on end)  \(.ref)  \(.title)"
    end
'
