# @vicinae.schemaVersion 1
# @vicinae.title Add Task
# @vicinae.description Add a task to Aven, with an optional due date.
# @vicinae.packageName Aven
# @vicinae.icon ✅
# @vicinae.mode silent
# @vicinae.keywords ["aven", "todo", "capture"]
# @vicinae.argument1 { "type": "text", "placeholder": "task" }
# @vicinae.argument2 { "type": "text", "placeholder": "due: fri, tomorrow, 3d", "optional": true }

# Vicinae shows the first line of stdout, as a toast when the script fails.
title=${1:-}
read -r due <<<"${2:-}"
due=${due,,}

# Aven rejects a bare weekday as ambiguous; "next fri" is the first one after today.
case $due in
mon | monday | tue | tues | tuesday | wed | wednesday | thu | thur | thurs | thursday | fri | friday | sat | saturday | sun | sunday)
  due="next $due"
  ;;
esac

args=(--project "$AVEN_CAPTURE_PROJECT")
if [[ -n $due ]]; then
  args+=(--due "$due")
fi

if ! out=$(aven add "${args[@]}" -- "$title" 2>&1); then
  if [[ $out =~ hint=\"([^\"]*)\" ]]; then
    out="Not added: ${BASH_REMATCH[1]}"
  fi
  echo "$out"
  exit 1
fi

# created INB-7KQ9 ref=7KQ9 project=inbox status=inbox priority=none due_on=2027-01-08 title="..."
read -r _ ref _ <<<"$out"
if [[ $out =~ \ due_on=([0-9-]+)\  ]]; then
  echo "Added $ref, due ${BASH_REMATCH[1]}"
else
  echo "Added $ref"
fi
