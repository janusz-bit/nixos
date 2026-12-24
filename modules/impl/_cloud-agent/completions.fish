# Podpowiedzi Tab dla cloud-agent. Opcje mają odpowiadać usage_cmd w cloud-agent.sh.
# Listy repozytoriów i PR-ów pochodzą na żywo z gh (około sekundy na odpowiedź).

function __cloud_agent_repos
    gh repo list --limit 50 --json nameWithOwner,description \
        --jq '.[] | "\(.nameWithOwner)\t\(.description // "")"' 2>/dev/null
end

# Z podanym --repo numery PR-ów tego repozytorium, bez niego pełne adresy wszystkich
# otwartych PR-ów użytkownika (adres zawiera repozytorium, więc --repo jest zbędne).
function __cloud_agent_prs
    set -l tokens (commandline -xp)
    if set -l i (contains -i -- --repo $tokens); and set -q tokens[(math $i + 1)]
        gh pr list --repo $tokens[(math $i + 1)] --state open --limit 50 --json number,title \
            --jq '.[] | "\(.number)\t\(.title)"' 2>/dev/null
    else
        gh search prs --author=@me --state=open --limit 50 --json url,title \
            --jq '.[] | "\(.url)\t\(.title)"' 2>/dev/null
    end
end

# Prawda, gdy status/post nie ma jeszcze numeru ani adresu PR.
function __cloud_agent_needs_pr
    __fish_seen_subcommand_from status post
    and not string match -qr '^(#?[1-9][0-9]*|https://github\.com/.+/pull/.+)$' -- (commandline -xpc)
end

function __cloud_agent_needs_template
    __fish_seen_subcommand_from prompt
    and not __fish_seen_subcommand_from claude-routine antigravity-automation handoff
end

complete -c cloud-agent -f

# Polecenia
complete -c cloud-agent -n __fish_use_subcommand -a doctor -d 'Check gh authentication, repo and cf:* labels'
complete -c cloud-agent -n __fish_use_subcommand -a init -d 'Bootstrap a repo: labels, docs, untracked PRs'
complete -c cloud-agent -n __fish_use_subcommand -a init-labels -d 'Create or update the 8 cf:* labels'
complete -c cloud-agent -n __fish_use_subcommand -a queue -d 'List open cloud-factory PRs'
complete -c cloud-agent -n __fish_use_subcommand -a status -d 'Inspect one PR: history, CI, merge gate'
complete -c cloud-agent -n __fish_use_subcommand -a post -d 'Post a cf:v1 update to a PR'
complete -c cloud-agent -n __fish_use_subcommand -a prompt -d 'Print a prompt for Claude or Antigravity'
complete -c cloud-agent -n __fish_use_subcommand -a help -d 'Show help for a command'
complete -c cloud-agent -n '__fish_seen_subcommand_from help; and __fish_is_nth_token 2' \
    -a 'doctor init init-labels queue status post prompt' -d 'Show its help'
complete -c cloud-agent -s h -l help -d 'Show help'

# Argumenty
complete -c cloud-agent -n __cloud_agent_needs_pr -k -a '(__cloud_agent_prs)'
complete -c cloud-agent -n __cloud_agent_needs_template -a "claude-routine\t'Claude: claude.ai/code/routines'
antigravity-automation\t'Antigravity: /automation'
handoff\t'SPEC comment template'"

# Opcje wspólne
complete -c cloud-agent -n '__fish_seen_subcommand_from doctor init init-labels queue status post prompt' \
    -l repo -x -k -a '(__cloud_agent_repos)' -d 'Target repository'
complete -c cloud-agent -n '__fish_seen_subcommand_from doctor init queue status post' \
    -l json -d 'Machine-readable JSON'
complete -c cloud-agent -n '__fish_seen_subcommand_from init prompt' \
    -l mode -x -a "queue\t'Handle PRs only' backlog\t'Also claim TODO.md items'" -d 'Prompt mode'
complete -c cloud-agent -n '__fish_seen_subcommand_from init prompt post' \
    -l max-rounds -x -a '3 5' -d 'Review/fix round cap'
complete -c cloud-agent -n '__fish_seen_subcommand_from init prompt' \
    -l max-open -x -a '1 2 3 4' -d 'Max open PRs per agent'
complete -c cloud-agent -n '__fish_seen_subcommand_from status post' \
    -l trusted-author -x -d 'Trust an additional GitHub login'

# init, queue, prompt
complete -c cloud-agent -n '__fish_seen_subcommand_from init' -l skip-labels -d 'Do not create or modify labels'
complete -c cloud-agent -n '__fish_seen_subcommand_from queue' -l turn -x -a 'claude antigravity human all' -d 'Filter by whose turn it is'
complete -c cloud-agent -n '__fish_seen_subcommand_from queue' -l all-open -d 'Include PRs without cf:* labels'
complete -c cloud-agent -n '__fish_seen_subcommand_from prompt' -l owner -x -d 'Trusted GitHub author login'
complete -c cloud-agent -n '__fish_seen_subcommand_from prompt' -l role-focus -x -d 'Backlog focus hint'

# post
set -l post '__fish_seen_subcommand_from post'
complete -c cloud-agent -n $post -l from -x -a 'claude antigravity coordinator human' -d 'Who is posting'
complete -c cloud-agent -n $post -l to -x -a 'claude antigravity coordinator human none' -d 'Whose turn is next'
complete -c cloud-agent -n $post -l kind -x -d 'Event type' -a "HANDOFF\t'Ask for a review'
REVIEW\t'Review result (needs --verdict)'
FIX\t'Fixes pushed after a review'
HUMAN\t'Human decision: order changes or unblock'
SPEC\t'Task brief'
BLOCKED\t'Hand over to the human'"
complete -c cloud-agent -n $post -l verdict -x -a 'APPROVE CHANGES_REQUESTED COMMENT' -d 'Verdict for --kind REVIEW'
complete -c cloud-agent -n $post -l round -x -a '1 2 3' -d 'Override the round number'
complete -c cloud-agent -n $post -l head -x -d 'Assert the PR head SHA'
complete -c cloud-agent -n $post -l body -x -d 'Comment body'
complete -c cloud-agent -n $post -l body-file -r -F -d 'Read the comment body from a file'
complete -c cloud-agent -n $post -l allow-stale-head -d 'Bypass live head checks'
complete -c cloud-agent -n $post -l force-round -d 'Bypass the round cap'
complete -c cloud-agent -n $post -l dry-run -d 'Preview without touching GitHub'
