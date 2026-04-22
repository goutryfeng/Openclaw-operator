#!/bin/bash

# Openclaw 状态检查脚本
# 检查频率: 每 30 分钟
# 自动修复: 是

LOG_FILE="/Users/goutry/.openclaw/logs/health-check.log"
OPENCLAW_LABEL="ai.openclaw.gateway"
GATEWAY_PORT=18789

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

check_process() {
    # 检查进程是否运行
    PID=$(launchctl list | grep "$OPENCLAW_LABEL" | awk '{print $1}')
    if [ -z "$PID" ] || [ "$PID" = "-" ]; then
        log "❌ 进程未运行"
        return 1
    fi

    # 检查进程是否响应
    if ! kill -0 "$PID" 2>/dev/null; then
        log "❌ 进程 $PID 无响应"
        return 1
    fi

    log "✅ 进程运行中 (PID: $PID)"
    return 0
}

check_gateway() {
    # 检查 Gateway 端口是否响应
    if ! curl -s "http://127.0.0.1:$GATEWAY_PORT/__openclaw__/health" > /dev/null 2>&1; then
        log "❌ Gateway 端口 $GATEWAY_PORT 无响应"
        return 1
    fi

    log "✅ Gateway 正常"
    return 0
}

check_errors() {
    # 检查最近日志是否有错误
    ERROR_COUNT=$(tail -100 "$HOME/.openclaw/logs/gateway.log" 2>/dev/null | grep -iE "(error|exception|crash|fail)" | wc -l)

    if [ "$ERROR_COUNT" -gt 5 ]; then
        log "⚠️  发现 $ERROR_COUNT 个错误"
        return 1
    fi

    log "✅ 日志无异常"
    return 0
}

fix_restart() {
    log "🔧 尝试重启 Openclaw..."
    launchctl stop "$OPENCLAW_LABEL"
    sleep 2
    launchctl start "$OPENCLAW_LABEL"
    sleep 5

    # 检查是否恢复
    if launchctl list | grep "$OPENCLAW_LABEL" | grep -v "^-" > /dev/null; then
        log "✅ 重启成功"
        return 0
    else
        log "❌ 重启失败，需要手动处理"
        return 1
    fi
}

# 主逻辑
log "========== 开始检查 =========="

PROCESS_OK=true
GATEWAY_OK=true
ERRORS_OK=true

check_process || PROCESS_OK=false
check_gateway || GATEWAY_OK=false
check_errors || ERRORS_OK=false

if [ "$PROCESS_OK" = false ] || [ "$GATEWAY_OK" = false ]; then
    log "🔧 检测到问题，开始自动修复..."
    fix_restart
fi

if [ "$ERRORS_OK" = false ]; then
    # 有错误但服务还在运行，记录下来
    tail -20 "$HOME/.openclaw/logs/gateway.log" 2>/dev/null | grep -iE "(error|exception)" >> "$LOG_FILE"
fi

log "========== 检查完成 =========="
log ""
