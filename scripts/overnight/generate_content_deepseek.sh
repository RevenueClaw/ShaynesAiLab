#!/usr/bin/env bash
# Shayne's AI Lab — Auto Content Generator (DeepSeek V4 Flash)
# Uses OpenRouter API for high-quality AI tool comparison articles.
# 
# Why DeepSeek V4 Flash vs phi4-mini (3.8B):
# - Better writing quality, fewer slop phrases
# - Handles 500-800 word articles in one pass (no retries)
# - More nuanced comparisons and pricing analysis
# - Faster generation (API response vs local inference)
#
# Cost: ~$0.06/article (DeepSeek V4 Flash, 1500-2000 tokens/response)
#
# Schedule: nightly at 1:00 AM EDT
# API: OpenRouter → moonshotai/kimi-k3

set -euo pipefail
umask 002

# Load credentials
CRED_FILE="/home/rock/.openclaw/credentials/shaynesailab.env"
if [ -f "$CRED_FILE" ]; then
    source "$CRED_FILE"
else
    echo "ERROR: Missing credential file $CRED_FILE" >&2
    exit 1
fi

if [ -z "${OPENROUTER_API_KEY:-}" ]; then
    echo "ERROR: OPENROUTER_API_KEY not set in $CRED_FILE" >&2
    exit 1
fi

REPO_DIR="/home/rock/workspace/ShaynesAiLab"
BLOG_DIR="$REPO_DIR/blog"
SCRIPTS_DIR="$REPO_DIR/scripts"
ARTICLES_FILE="$BLOG_DIR/articles.json"
STATE_FILE="$SCRIPTS_DIR/content_state_deepseek.json"
LOG_DIR="$SCRIPTS_DIR/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/content_gen_deepseek_$(date +%Y-%m-%d).log"

echo "[$(date)] Starting ShayneAiLab DeepSeek content generation..." | tee -a "$LOG_FILE"

# Article topics — expanded for daily generation
TOPICS=(
    '{"topic":"Cron Anti-Timeout: How Map-Reduce Dispatch Ends Nightly Timeout Cascades","slug":"cron-anti-timeout-map-reduce","focus":"Map-reduce cron dispatch with per-task budgets and atomic single-item queues so long batch jobs stop dying on scheduler timeouts"}'
    '{"topic":"SHA-256 First: Change Detection That Stops Paying LLMs for Noise","slug":"sha256-first-change-detection","focus":"Snapshot hashing before reasoning - SHA-256 change detection for competitor pages, docs, and price monitors so the model only reads real diffs"}'
    '{"topic":"SQLite Work Queues: Durable Job State for Agents Without a Server","slug":"sqlite-work-queues-for-agents","focus":"SQLite (WAL + FTS5) as the coordination layer for agent jobs: claim rows, heartbeat TTLs, retry bookkeeping, and a searchable audit trail"}'
    '{"topic":"Local Ollama + Cloud Routing: A Cost-Aware Model Dispatch Table","slug":"ollama-vs-cloud-routing","focus":"Routing matrix across local Ollama models, budget API workhorses, and frontier APIs - capability, context length, cost, and fallback design"}'
    '{"topic":"AI Agent Failure Modes: What Breaks at 3 AM and How to Catch It","slug":"ai-agent-failure-modes","focus":"Practical failure catalog for autonomous agents - API outages, context overflow, prompt creep, runaway loops - with watchdog and kill-on-sight patterns"}'
    '{"topic":"Claude Code vs Cursor vs Codex: Which Agentic Coder Fits Your Ops Stack?","slug":"claude-code-vs-cursor-vs-codex","focus":"Hands-on comparison of agentic coding tools for automation work: repo awareness, terminal access, pricing, and where each wins"}'
    '{"topic":"Idempotent Cron Jobs for AI Agents: Retry Without Regret","slug":"idempotent-agent-cron-jobs","focus":"Designing agent tasks that can safely re-run: unique constraints, dedupe keys, state machines, and exactly-once effects on external services"}'
    '{"topic":"n8n vs Make vs Zapier for Agent Pipelines in 2026","slug":"n8n-vs-make-vs-zapier-agents","focus":"Comparing workflow platforms as the glue layer around AI agents - webhooks, error handling, self-hosting, and per-task pricing math"}'
    '{"topic":"Multi-Node Agent Swarms: Routing Tasks Across Three Machines on a Home LAN","slug":"multi-node-agent-swarms","focus":"Orchestrating cheap + powerful nodes (ARM SBC, Pi, GPU laptop): task routing rules, thermal guards, fallback gateways, and zero-token watchdogs"}'
    '{"topic":"Strip the HTML Before Your LLM Sees It: A 90% Token Diet","slug":"strip-html-before-llm-token-diet","focus":"Pre-filtering feeds, emails, and pages to clean text before model calls - regex + unescape pipelines, size ceilings, and measured cost drops"}'
    '{"topic":"Best Open-Source AI Stack for Small Ops Teams (2026)","slug":"best-open-source-ai-stack-ops","focus":"Ollama, llama.cpp, vLLM, SQLite, cron - honest comparison of the open-source pieces that run production agent workflows without SaaS pricing"}'
    '{"topic":"Deterministic QA Gates: Python Checks Before the LLM Acts","slug":"deterministic-qa-gates-agents","focus":"Validation-first agent pipelines - schema checks, link assertion, hash verification - so models only touch judgment calls"}'
    '{"topic":"Self-Hosting an AI Agent Workflow Without a Server","slug":"self-host-agent-no-server","focus":"Running durable agent jobs on a laptop or SBC with SQLite + cron - no cloud, no Docker required, full data ownership"}'
    '{"topic":"Claude Code Agent Kits: What to Build First in Your First Weekend","slug":"claude-code-agent-kits-first-build","focus":"A concrete starter path for building agent workflows with Claude Code - repo layout, SQLite queue, first automation, guardrails"}'
    '{"topic":"Running Agents on a $50 SBC vs Cloud: The Real Cost Breakdown","slug":"agents-on-sbc-vs-cloud-cost","focus":"Monthly cost math for a Raspberry Pi/Rock 5B agent host vs cloud VMs and serverless - power, hardware, reliability trade-offs"}'
    '{"topic":"Agent Memory with SQLite FTS5: Searchable, Durable, Free","slug":"agent-memory-sqlite-fts5","focus":"Using SQLite FTS5 as agent long-term memory - schema, ranking, and retrieval patterns that beat a vector DB for small corpora"}'
    '{"topic":"Retry Storms: Why Your Agent Bill Spiked Overnight","slug":"retry-storms-agent-bill","focus":"Diagnosing runaway retries - backoff, jitter, circuit breakers, and per-task budgets that stop a transient error becoming a $50 night"}'
    '{"topic":"Building a Price-Drop Agent in Python + SQLite","slug":"price-drop-agent-python-sqlite","focus":"A working price monitor - hash snapshots, diff detection, alert dispatch - the same pattern behind production deal trackers"}'
    '{"topic":"Cursor vs Claude Code for Repo-Scale Automation","slug":"cursor-vs-claude-code-repo-automation","focus":"Agentic coders on a real multi-file repo - context handling, terminal access, review loops, and cost per task"}'
    '{"topic":"Prompt Caching: The 4x Cost Cut Most Agent Builders Miss","slug":"prompt-caching-4x-cost-cut","focus":"Structuring prompts for provider cache hits - stable prefixes, cache TTLs, and measured savings on repetitive agent calls"}'
    '{"topic":"Zero-Token Watchdogs: Health Checks That Cost Nothing","slug":"zero-token-agent-watchdogs","focus":"Shell/Python watchdogs for agents - heartbeat files, TTL checks, and DOWN/RECOVERED alerts that never call an LLM"}'
    '{"topic":"Agent Observability Without SaaS: Logs, Hashes, and a SQLite Ledger","slug":"agent-observability-sqlite-ledger","focus":"A local audit trail for agents - structured logs, content hashes, run ledgers - so you can reconstruct any decision"}'
    '{"topic":"From Cron to Agent: When to Upgrade Your Automation","slug":"cron-to-agent-upgrade","focus":"A decision framework - what belongs in deterministic cron vs an LLM step - with cost and reliability criteria"}'
    '{"topic":"Local LLM vs API for Agent Workloads: A Decision Table","slug":"local-llm-vs-api-decision-table","focus":"Capability, context length, cost, and latency compared - plus a hybrid routing pattern that uses each where it wins"}'
    '{"topic":"Exactly-Once Effects on External APIs","slug":"exactly-once-external-api-effects","focus":"Idempotency keys, dedupe tables, and state machines so an agent never double-charges, double-emails, or double-posts"}'
    '{"topic":"The 3 AM Failure Catalog: Kill Switches for Runaway Agents","slug":"runaway-agent-kill-switches","focus":"Hard stops for loops, spend caps, timeouts, and per-run budgets - the guardrails that keep a bug from becoming an incident"}'
    '{"topic":"Shipping an Agent That Does Not Invent Prices","slug":"agent-no-invented-prices","focus":"Grounded pricing pipelines - source-of-truth lookups, validation gates, and never-LLM-numbers rules for commerce content"}'
    '{"topic":"Token Budgets per Task: A Cost-Governor Pattern","slug":"token-budget-cost-governor","focus":"Per-task and per-day spend governors - caps, alerts, and graceful degradation so one job cannot drain the budget"}'
    '{"topic":"Scheduled Agents on a Home LAN: Tailscale + cron + SQLite","slug":"home-lan-scheduled-agents","focus":"Wiring a private agent fleet - tailnet access, host cron, SQLite state - without exposing services to the internet"}'
    '{"topic":"How I Cut Agent Inference Cost 70% With Routing Rules","slug":"cut-agent-inference-cost-routing","focus":"Real routing rules - cheap-first, escalate-on-failure, capability filters - with before/after spend numbers"}'
    '{"topic":"Agent Kits vs SaaS Automations: Total Cost of Ownership","slug":"agent-kits-vs-saas-tco","focus":"Compare a self-hosted Python/SQLite agent kit against Zapier/Make subscriptions over 12 months - seats, tasks, and lock-in"}'
    '{"topic":"A Minimal Python Agent Framework (200 Lines, Zero Dependencies)","slug":"minimal-python-agent-framework","focus":"Build the core loop yourself - task claim, execute, checkpoint, retry - so you understand every moving part you ship"}'
    '{"topic":"Checkpoint and Resume for Long Agent Jobs","slug":"checkpoint-resume-long-jobs","focus":"Durable progress for multi-step jobs - write-through state, atomic commits, and safe resume after a crash or timeout"}'
    '{"topic":"WAL Mode + Busy Timeouts: SQLite Under Concurrent Agents","slug":"sqlite-wal-concurrent-agents","focus":"Multi-agent SQLite tuning - WAL, busy_timeout, snapshot crashes, and schema migrations that do not block readers"}'
    '{"topic":"Deploying Agents on a Raspberry Pi: What Actually Works","slug":"deploy-agents-raspberry-pi","focus":"ARM SBC practicalities - thermals, storage, service units, and which agent workloads belong on cheap always-on hardware"}'
    '{"topic":"Your Agent Needs a Ledger, Not Just Logs","slug":"agent-needs-a-ledger","focus":"Append-only ledgers for agent actions - what to record, how to query it, and why logs alone cannot answer what changed"}'
)

API_URL="https://openrouter.ai/api/v1/chat/completions"

generate_article() {
    local topic="$1"
    local slug="$2"
    local focus="$3"
    local date=$(date +%Y-%m-%d)
    local output_dir="$BLOG_DIR/$slug"
    local output_file="$output_dir/index.html"
    
    # Only generate if output doesn't exist or is older than 14 days
    if [ -f "$output_file" ]; then
        local age=$(( ($(date +%s) - $(stat -c %Y "$output_file")) / 86400 ))
        if [ $age -lt 14 ]; then
            echo "[$(date)] Skipping $slug — generated $age days ago (min 14 days between refresh)" | tee -a "$LOG_FILE"
            return 0
        fi
    fi
    
    echo "[$(date)] Generating: $topic ($slug)" | tee -a "$LOG_FILE"
    echo "Focus: $focus" | tee -a "$LOG_FILE"
    echo "Model: moonshotai/kimi-k3 via OpenRouter" | tee -a "$LOG_FILE"
    
    export OPENROUTER_API_KEY GEN_TOPIC="$topic" GEN_FOCUS="$focus"
    
    # Generate via OpenRouter
    BODY=$(python3 << 'PYEOF' 2>/dev/null
import json, urllib.request, os, sys

API_URL = "https://openrouter.ai/api/v1/chat/completions"
API_KEY = os.environ.get("OPENROUTER_API_KEY", "")
TOPIC = os.environ.get("GEN_TOPIC", "")
FOCUS = os.environ.get("GEN_FOCUS", "")

system_prompt = "You are a technical blogger for Shayne's AI Lab, which sells self-install AgentKits - pure Python + SQLite workflow kits that work with ANY AI agent or automation stack (Claude Code, Cursor, Codex, ChatGPT, n8n, plain cron) and are battle-tested in a production OpenClaw swarm. Write direct, practical posts for ops and engineering teams at 1-50 person companies. Be specific about pricing, code, and real-world trade-offs. No hype, no superlatives, and never pitch consulting, retainers, discovery calls, or workshops. Include affiliate links where relevant."

user_prompt = f"""Write a 500-800 word blog article for shaynesailab.com on the topic: "{TOPIC}"

Focus: {FOCUS}

Requirements:
- Write for ops leaders and builders using any AI agent stack: Claude Code, Cursor, Codex, ChatGPT, n8n, cron, OpenClaw
- Practical, specific, and genuinely useful
- No hype, no "revolutionary" language, no superlatives
- Compare tools honestly — strengths and weaknesses
- Include a "Quick Verdict" section at the top (1-2 sentences)
- Sections: Overview, Head-to-Head (if comparison), Price Comparison, Who Each Is For, Quick Verdict
- Output ONLY the body HTML (no html/head/body tags)
- Use semantic HTML (h2, h3, p, ul, table where appropriate)
- Include affiliate disclosure at the top
- Use class "affiliate-link" on any affiliate links
- For Make.com link use: <a href="https://www.make.com/en/register?pc=shaynesailab" class="affiliate-link">Make.com</a>
- For ClickUp link use: <a href="https://try.web.clickup.com/0vmcctxnm95e" class="affiliate-link">ClickUp</a>
- For Fireflies link use: <a href="https://fireflies.ai/?fpr=shayne10" class="affiliate-link">Fireflies.ai</a>
- Keep the tone neutral, not promotional
- End with a "Next Steps" section (h2) whose inline CTAs point ONLY to: our AgentKits (/products#kit-1 - Anti-Timeout Cron & SQLite Vault, $49; /products#kit-2 - SHA-256 Pricing-Diff Radar, $69; /products#kit-3 - Multi-Node Orchestrator & QA Bundle, $149; pick the 1-2 most relevant), the free guide (/cheatsheet - The OpenClaw Anti-Timeout & Multi-Node Routing Cheatsheet), the free Ops Diagnostic (/diagnostic), and live compute/API telemetry (https://chipradar.io).
- Include ONE mid-article callout (a plain <div> with a bold line, a one-sentence pitch, and two links: /diagnostic and /products) placed after the 2nd <h2>."""

payload = {
    'model': 'moonshotai/kimi-k3',
    'messages': [
        {'role': 'system', 'content': system_prompt},
        {'role': 'user', 'content': user_prompt}
    ],
    'temperature': 0.5,
    'max_tokens': 3000
}

req = urllib.request.Request(
    API_URL,
    data=json.dumps(payload).encode(),
    headers={
        'Content-Type': 'application/json',
        'Authorization': f'Bearer {API_KEY}',
        'HTTP-Referer': 'https://shaynesailab.com',
        'X-Title': 'ShayneAiLab Content Generator'
    }
)
def call(maxtok):
    p = dict(payload)
    p['max_tokens'] = maxtok
    r = urllib.request.Request(
        API_URL,
        data=json.dumps(p).encode(),
        headers={
            'Content-Type': 'application/json',
            'Authorization': f'Bearer {API_KEY}',
            'HTTP-Referer': 'https://shaynesailab.com',
            'X-Title': 'ShayneAiLab Content Generator'
        }
    )
    resp = urllib.request.urlopen(r, timeout=180)
    data = json.loads(resp.read())
    if data.get('error'):
        return None
    choices = data.get('choices') or []
    if not choices:
        return None
    if choices[0].get('finish_reason') != 'stop':
        return None  # truncated (reasoning ate max_tokens) — retry with bigger budget
    content = (choices[0].get('message') or {}).get('content')
    # kimi-k3 is a reasoning model: if max_tokens is exhausted by reasoning,
    # content comes back None/empty (2026-12-04 incident: literal "None" shipped).
    if not isinstance(content, str) or len(content.strip()) < 200 or content.strip() == 'None':
        return None
    return content

body = None
for maxtok in (8000, 12000):
    try:
        body = call(maxtok)
    except Exception:
        body = None
    if body:
        break
if not body:
    sys.exit(1)
print(body)
PYEOF
) || BODY=""
    
    WORDS=$(echo "$BODY" | wc -w)
    if [ -z "$BODY" ] || [ "$BODY" = "None" ] || [ "$WORDS" -lt 200 ]; then
        echo "[$(date)] ERROR: Failed to generate usable content for $slug (words=$WORDS)" | tee -a "$LOG_FILE"
        return 1
    fi
    
    echo "[$(date)] Content generated successfully ($WORDS words)" | tee -a "$LOG_FILE"
    
    mkdir -p "$output_dir"
    
    # Write the article HTML
    cat > "$output_file" <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>$topic — Shayne's AI Lab</title>
    <meta name="description" content="$(echo "$focus" | head -c 160)">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    <link rel="stylesheet" href="/design-system.css?v=20261130b">
    <meta property="og:title" content="$topic — Shayne's AI Lab">
    <meta property="og:description" content="$(echo "$focus" | head -c 160)">
    <meta property="og:type" content="article">
    <meta property="og:url" content="https://shaynesailab.com/blog/$slug">
    <meta property="og:image" content="https://shaynesailab.com/assets/shaynesailab-hero.png">
<meta name="twitter:card" content="summary_large_image">

    <script type="application/ld+json">
    {
        "@context": "https://schema.org",
        "@type": "Article",
        "headline": "$topic -- Shayne's AI Lab",
        "description": "$(echo "$focus" | head -c 160)",
        "url": "https://shaynesailab.com/blog/$slug/",
        "datePublished": "$(date +%Y-%m-%d)",
        "author": {"@type": "Person", "name": "Shayne"},
        "publisher": {"@type": "Organization", "name": "Shayne's AI Lab", "url": "https://shaynesailab.com"}
    }
    </script>
    <style>
        .article-body { max-width: 740px; margin: 0 auto; }
        .article-body h2 { margin-top: var(--space-xl); color: var(--text); }
        .article-body h3 { margin-top: var(--space-lg); color: var(--text); }
        .article-body p { margin-bottom: var(--space-sm); color: var(--text-secondary); line-height: 1.8; }
        .article-body ul, .article-body ol { margin-bottom: var(--space-md); color: var(--text-secondary); padding-left: 1.5rem; }
        .article-body li { margin-bottom: 0.3rem; }
        .article-body table { width: 100%; border-collapse: collapse; margin: var(--space-md) 0; }
        .article-body th, .article-body td { padding: 0.7rem 1rem; text-align: left; border-bottom: 1px solid var(--border); }
        .article-body th { color: var(--text-muted); font-weight: 600; font-size: 0.85rem; text-transform: uppercase; }
        .article-body td { color: var(--text-secondary); font-size: 0.95rem; }
        .article-body .affiliate-disclosure { border-left: 2px solid var(--brand-amber); padding: 0.5rem 1rem; margin-bottom: var(--space-lg); background: var(--brand-amber-soft); border-radius: 4px; }
        .article-body a.affiliate-link { color: var(--brand-teal-light); text-decoration: underline; text-decoration-style: dotted; }
        .article-meta { font-size: 0.85rem; color: var(--text-dim); margin-bottom: var(--space-lg); text-align: center; }
    </style>
</head>
<body>
    <nav>
        <div class="container">
            <a href="/" class="logo" aria-label="Shayne's AI Lab home">
                <svg class="logo-icon" viewBox="0 0 48 48" fill="none" xmlns="http://www.w3.org/2000/svg" aria-hidden="true"><path d="M24 4v12M20 16h8M18 16l-8 24c0 2.2 1.8 4 4 4h20c2.2 0 4-1.8 4-4l-8-24" stroke="url(#gradient)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/><circle cx="24" cy="32" r="6" stroke="url(#gradient)" stroke-width="2"/><path d="M16 36l-4 4M32 36l4 4M24 40v6M12 32H6M42 32h-6" stroke="url(#gradient)" stroke-width="2" stroke-linecap="round"/><defs><linearGradient id="gradient" x1="6" y1="4" x2="42" y2="44" gradientUnits="userSpaceOnUse"><stop stop-color="#2dd4bf"/><stop offset="1" stop-color="#06b6d4"/></linearGradient></defs></svg>
                Shayne's AI Lab
            </a>
            <ul class="nav-links" role="menubar">
                <li><a href="/services" role="menuitem">Services</a></li>
                <li><a href="/products" role="menuitem">Products</a></li>
                <li><a href="/blog" class="active" role="menuitem">Blog</a></li>
                <li><a href="/resources" role="menuitem">Resources</a></li>
                <li><a href="/about" role="menuitem">About</a></li>
                <li><a href="/contact" role="menuitem">Contact</a></li>
            </ul>
            <button class="mobile-menu-btn" aria-label="Open menu"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/></svg></button>
        </div>
    </nav>

    <section class="hero">
        <div class="hero-glow" aria-hidden="true"></div>
        <div class="container" style="max-width: 740px;">
            <span class="section-label">Blog</span>
            <h1>$topic</h1>
            <p class="article-meta">$(date '+%B %d, %Y')</p>
        </div>
    </section>

    <section class="section section-alt">
        <div class="container">
            <div class="article-body">
                $BODY
            </div>
        </div>
    </section>

    <!-- Inline email capture CTA -->
    <section class="section" style="text-align:center;background:var(--bg-glass);border:1px solid var(--border);border-radius:12px;margin:2rem auto;max-width:600px;padding:2rem 1.5rem;">
        <h3 style="margin-bottom:0.5rem;">Get Weekly Ops Tips</h3>
        <p style="color:var(--text-muted);margin-bottom:1rem;font-size:0.9rem;">Free automation workflows, tool comparisons, and ops templates — once a week, no spam.</p>
        <form id="blog-subscribe-form" style="display:flex;gap:0.5rem;max-width:400px;margin:0 auto;">
            <input type="email" name="email" placeholder="you@example.com" required style="flex:1;padding:0.6rem 1rem;border:1px solid var(--border);border-radius:8px;background:var(--bg-card);color:var(--text);font-size:0.9rem;">
            <button type="submit" class="btn btn-primary" style="white-space:nowrap;flex-shrink:0;">Subscribe</button>
        </form>
        <p style="margin-top:0.5rem;font-size:0.78rem;color:var(--text-dim);">No spam, ever. <a href="/privacy">Privacy policy</a>.</p>
        <div id="blog-subscribe-success" style="display:none;"><p style="color:var(--brand-green);">✓ Check your email!</p></div>
    </section>

    <script>
    document.addEventListener('DOMContentLoaded',function(){var f=document.getElementById('blog-subscribe-form');if(!f)return;f.addEventListener('submit',async function(e){e.preventDefault();var em=this.querySelector('input[type=email]').value;var b=this.querySelector('button');b.disabled=true;b.textContent='Sending...';try{var r=await fetch('/api/starter-kit',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:em,source:'blog-cta'})});if(r.ok){f.style.display='none';document.getElementById('blog-subscribe-success').style.display='block'}}catch(e){}b.disabled=false;b.textContent='Subscribe'})});
    </script>

    <section class="section" style="text-align:center;">
        <div class="container">
            <span class="section-label">Share This Article</span>
            <p style="color:var(--text-muted);">If you found this useful, share it with someone else.</p>
            <p style="margin-bottom:var(--space-md);">
                <a href="https://twitter.com/intent/tweet?text=$topic%20—%20a%20practical%20comparison%20for%20ops%20teams&url=https://shaynesailab.com/blog/$slug" target="_blank" rel="noopener" style="display:inline-block; padding:0.4rem 1rem; margin:0.25rem; background:var(--bg-glass); border:1px solid var(--border); border-radius:var(--radius-sm); color:var(--text-secondary); text-decoration:none; font-size:0.85rem;">Share on Twitter</a>
                <a href="https://www.linkedin.com/sharing/share-offsite/?url=https://shaynesailab.com/blog/$slug" target="_blank" rel="noopener" style="display:inline-block; padding:0.4rem 1rem; margin:0.25rem; background:var(--bg-glass); border:1px solid var(--border); border-radius:var(--radius-sm); color:var(--text-secondary); text-decoration:none; font-size:0.85rem;">Share on LinkedIn</a>
            </p>
        </div>
    </section>

    <section class="section" style="text-align:center;">
        <div class="container">
            <span class="section-label">Keep Exploring</span>
            <h2>Put This Into Production</h2>
            <a href="/diagnostic" class="btn btn-primary">Run the Free Ops Diagnostic</a>
            <a href="/products" class="btn btn-primary">Browse the AgentKits (\$49+)</a>
            <a href="/cheatsheet" class="btn btn-secondary">Get the Free Cheatsheet</a>
            <a href="https://chipradar.io" target="_blank" rel="noopener" class="btn btn-secondary">Live AI Compute Telemetry</a>
        </div>
    </section>

    <footer>
        <div class="container">
            <ul class="footer-links">
                <li><a href="/services">Services</a></li>
                <li><a href="/products">Products</a></li>
                <li><a href="/blog">Blog</a></li>
                <li><a href="/resources">Resources</a></li>
                <li><a href="/about">About</a></li>
                <li><a href="/contact">Contact</a></li>
            </ul>
            <p>&copy; 2026 Shayne's AI Lab</p>
            <p style="font-size:0.78rem; color:var(--text-dim); margin-top:var(--space-xs);">Some links on this site are affiliate links. We may earn a commission if you purchase through them, at no extra cost to you.</p>
        </div>
        <p style="font-size:0.78rem;color:var(--text-dim);margin-top:0.5rem;">As an Amazon Associate we earn from qualifying purchases. Amazon pricing is not included in price tracking/graph. We do not issue alerts for any products through Amazon.</p>
    </footer>
    <script>
        document.querySelector('.mobile-menu-btn')?.addEventListener('click',function(){const e=document.querySelector('.nav-links');const n=e.style.display==='flex';e.style.display=n?'none':'flex';e.style.flexDirection='column';e.style.position='absolute';e.style.top='100%';e.style.left='0';e.style.right='0';e.style.background='var(--bg-glass)';e.style.backdropFilter='blur(14px)';e.style.padding='1rem 1.5rem';e.style.borderBottom='1px solid var(--border)';e.style.gap='0.75rem';this.setAttribute('aria-expanded',String(!n));});
    </script>
    <script src="/scripts/conversion.js?v=20261130a" defer></script>
    <script defer src='https://static.cloudflareinsights.com/beacon.min.js' data-cf-beacon='{"token": "***"}'></script>
</body>
</html>
EOF
    
    # Update articles index
    if [ ! -f "$ARTICLES_FILE" ]; then
        echo '[]' > "$ARTICLES_FILE"
    fi
    
    python3 -c "
import json
articles = json.load(open('$ARTICLES_FILE'))
article = {
    'title': '$topic',
    'slug': '$slug',
    'date': '$date',
    'description': '$(echo "$focus" | sed "s/'/\\\\'/g")',
    'url': '/blog/$slug'
}
articles = [a for a in articles if a['slug'] != '$slug']
articles.insert(0, article)
json.dump(articles, open('$ARTICLES_FILE', 'w'), indent=2)
" 2>/dev/null
    
    echo "[$(date)] Generated: $slug → $output_file" | tee -a "$LOG_FILE"
    sleep 1
}

build_blog_index() {
    echo "[$(date)] Building blog index page..." | tee -a "$LOG_FILE"
    if [ ! -f "$ARTICLES_FILE" ]; then
        echo "[$(date)] No articles yet, skipping index build" | tee -a "$LOG_FILE"
        return 0
    fi
    python3 << 'PYEOF'
import json
import os
REPO_DIR = os.environ.get('REPO_DIR', '/home/rock/workspace/ShaynesAiLab')

with open(os.path.join(REPO_DIR, 'blog', 'articles.json')) as f:
    articles = json.load(f)

cards = []
for a in articles:
    desc = a.get('description', '').replace('\u2014', '&mdash;').replace('\u2013', '&ndash;')
    cards.append(
        '<article class="post-card card"><div class="meta">' + a['date'] + '</div>'
        '<h3><a href="' + a['url'] + '">' + a['title'] + '</a></h3>'
        '<p>' + desc + '</p></article>'
    )
card_html = '\n'.join(cards)

with open(os.path.join(REPO_DIR, 'blog', 'index.html')) as f:
    html = f.read()

pg_start = '<div class="post-grid" id="post-grid">'
pg_pos = html.index(pg_start)

# Find the end of the post-grid section by looking for the closing structure
# after the post-grid: </div>\n        </div>\n    </section>
search_start = pg_pos + len(pg_start)
section_end_marker = '</div>\n        </div>\n    </section>'
section_end = html.index(section_end_marker, search_start)

# Replace everything from post-grid start to section end
new_block = pg_start + '\n' + card_html + '\n            ' + section_end_marker
html = html[:pg_pos] + new_block + html[section_end + len(section_end_marker):]

with open(os.path.join(REPO_DIR, 'blog', 'index.html'), 'w') as f:
    f.write(html)
print(f'Blog index updated with {len(articles)} articles')
PYEOF
    echo "[$(date)] Blog index built" | tee -a "$LOG_FILE"
}

# Main logic
STATE=$(cat "$STATE_FILE" 2>/dev/null || echo '{"index":0}')
INDEX=$(echo "$STATE" | python3 -c "import sys,json; print(json.load(sys.stdin).get('index',0))" 2>/dev/null)
TOTAL=${#TOPICS[@]}

TOPIC_DATA=$(echo "${TOPICS[$INDEX]}" | python3 -c "
import sys,json
d=json.load(sys.stdin)
print(d['topic']);print(d['slug']);print(d['focus'])
" 2>/dev/null)

if [ -n "$TOPIC_DATA" ]; then
    TOPIC=$(echo "$TOPIC_DATA" | sed -n '1p')
    SLUG=$(echo "$TOPIC_DATA" | sed -n '2p')
    FOCUS=$(echo "$TOPIC_DATA" | sed -n '3p')
    generate_article "$TOPIC" "$SLUG" "$FOCUS" || true
fi

# Bump index for next run
NEXT_INDEX=$(( (INDEX + 1) % TOTAL ))
echo "{\"index\":$NEXT_INDEX}" > "$STATE_FILE"

# Rebuild blog index after adding new article
build_blog_index

# Generate social media draft
if [ -n "${SLUG:-}" ] && [ -d "$BLOG_DIR/$SLUG" ]; then
    SOCIAL_DIR="$SCRIPTS_DIR/overnight/social"
    mkdir -p "$SOCIAL_DIR"
    SOCIAL_DRAFT="$SOCIAL_DIR/${SLUG}_social.txt"
    cat > "$SOCIAL_DRAFT" <<ENDSOCIAL
📝 NEW: $TOPIC

A practical, no-hype comparison for ops teams.

Read the full comparison → https://shaynesailab.com/blog/$SLUG

#AITools #OpsTools #Automation
ENDSOCIAL
    echo "[$(date)] Social draft saved: $SOCIAL_DRAFT" | tee -a "$LOG_FILE"
fi

# Update sitemap.xml
python3 << 'PYEOF' 2>/dev/null
import json, os

REPO_DIR = "/home/rock/workspace/ShaynesAiLab"
ARTICLES_FILE = os.path.join(REPO_DIR, "blog", "articles.json")

pages = [
    {"loc": "https://shaynesailab.com/", "priority": "1.0", "changefreq": "weekly"},
    {"loc": "https://shaynesailab.com/blog", "priority": "0.9", "changefreq": "daily"},
    {"loc": "https://shaynesailab.com/resources", "priority": "0.8", "changefreq": "weekly"},
    {"loc": "https://shaynesailab.com/starter-kit", "priority": "0.8", "changefreq": "monthly"},
    {"loc": "https://shaynesailab.com/diagnostic", "priority": "0.7", "changefreq": "monthly"},
    {"loc": "https://shaynesailab.com/about", "priority": "0.7", "changefreq": "monthly"},
    {"loc": "https://shaynesailab.com/contact", "priority": "0.5", "changefreq": "monthly"},
    {"loc": "https://shaynesailab.com/privacy", "priority": "0.3", "changefreq": "yearly"},
]

try:
    with open(ARTICLES_FILE) as f:
        articles = json.load(f)
    for a in articles:
        pages.append({
            "loc": f"https://shaynesailab.com{a['url']}",
            "priority": "0.8",
            "changefreq": "monthly"
        })
except:
    pass

xml = '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
for p in pages:
    xml += f'  <url>\n    <loc>{p["loc"]}</loc>\n    <priority>{p["priority"]}</priority>\n    <changefreq>{p["changefreq"]}</changefreq>\n  </url>\n'
xml += '</urlset>'

with open(os.path.join(REPO_DIR, "sitemap.xml"), "w") as f:
    f.write(xml)
print(f"[sitemap] Updated with {len(pages)} URLs")
PYEOF

# Git commit and push
cd "$REPO_DIR"
git add -A
if git diff --cached --quiet; then
    echo "[$(date)] No changes to commit" | tee -a "$LOG_FILE"
else
    git commit -m "overnight: auto-generated content $(date +%Y-%m-%d)" || true
    git push origin main 2>&1 && echo "[$(date)] Changes pushed to origin main" | tee -a "$LOG_FILE" || echo "[$(date)] WARNING: git push failed" | tee -a "$LOG_FILE"
fi
