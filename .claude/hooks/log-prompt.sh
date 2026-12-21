#!/bin/sh
# 프롬프트 원문을 로컬 로그에 추가한다. 로그는 커밋하지 않는다.
# 표준 출력은 대화 맥락에 들어가므로 아무것도 출력하지 않는다. 실패해도 프롬프트를 막지 않는다.
dir="$CLAUDE_PROJECT_DIR/.claude/prompt-log"
mkdir -p "$dir"
jq -c '{at: (now | todate), session: .session_id, prompt: .prompt}' >> "$dir/$(date +%F).jsonl" 2>/dev/null
exit 0
