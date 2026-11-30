#!/usr/bin/env bash
# Batch generate all 8 AI tool articles for the initial content push
set -euo pipefail

for i in $(seq 0 7); do
    echo "{\"index\":$i}" > /home/rock/workspace/ShaynesAiLab/scripts/content_state_deepseek.json
    echo "=== Generating topic $i/8 ==="
    cd /home/rock/workspace/ShaynesAiLab && bash scripts/overnight/generate_content_deepseek.sh 2>&1
    echo "=== Done topic $i/8 ==="
    sleep 5
done

echo "=== All articles generated ==="
ls /home/rock/workspace/ShaynesAiLab/blog/*/index.html 2>/dev/null
echo "=== articles.json ==="
cat /home/rock/workspace/ShaynesAiLab/blog/articles.json