#!/usr/bin/env python3
"""
每日总结生成脚本 - 智能总结版
- 读取昨天的对话记录
- 用 AI 分析总结
- 生成 Word 文档
"""

import json
import os
import subprocess
from datetime import datetime, timedelta
from docx import Document
from docx.shared import Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH

# 日期设置
yesterday = datetime.now() - timedelta(days=1)
date_str = yesterday.strftime("%Y-%m-%d")
date_display = yesterday.strftime("%Y年%m月%d日")

# 路径设置
sessions_dir = os.path.expanduser("~/.openclaw/agents/goutry-claw/sessions")
output_dir = os.path.expanduser("~/Desktop/每日总结")
os.makedirs(output_dir, exist_ok=True)

# 获取所有会话文件
session_files = []
for f in os.listdir(sessions_dir):
    if f.endswith('.jsonl') and not f.endswith('.deleted.'):
        session_files.append(os.path.join(sessions_dir, f))

# 提取消息
messages = []
for filepath in session_files:
    with open(filepath, 'r', encoding='utf-8') as f:
        for line in f:
            try:
                data = json.loads(line)
                if data.get('type') == 'message':
                    msg = data.get('message', {})
                    role = msg.get('role')
                    content_list = msg.get('content', [])
                    
                    text = ""
                    for c in content_list:
                        if c.get('type') == 'text':
                            text = c.get('text', '')
                            break
                    
                    if text and role in ['user', 'assistant']:
                        ts = data.get('timestamp', '')
                        if ts:
                            try:
                                msg_time = datetime.fromisoformat(ts.replace('Z', '+00:00'))
                                if msg_time.date() == yesterday.date():
                                    # 清理消息（去除 metadata）
                                    if 'Conversation info' not in text and 'Sender (untrusted' not in text:
                                        messages.append({
                                            'role': role,
                                            'text': text[:300] if len(text) > 300 else text
                                        })
                            except:
                                pass
            except:
                pass

# 如果没有消息
if not messages:
    doc = Document()
    title = doc.add_heading(f'每日对话总结 - {date_display}', 0)
    title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    
    p = doc.add_paragraph()
    p.add_run('本文档由AI智能体 Goutry Claw生成').bold = True
    
    doc.add_paragraph()
    doc.add_heading('概览', level=1)
    doc.add_paragraph(f'日期：{date_display}')
    doc.add_paragraph('昨天没有对话记录')
    
    output_path = os.path.join(output_dir, f'对话总结_{date_str}.docx')
    doc.save(output_path)
    print(f"文档已保存: {output_path}（无对话）")
    exit(0)

# 构建对话文本用于总结
conversation_text = "\n\n".join([f"[{m['role']}]: {m['text']}" for m in messages[:30]])

# 用 Claude Code 总结
prompt = f"""请分析以下对话记录，生成一个结构化的总结。

总结要求：
1. 讨论了哪些话题
2. 完成了什么工作/任务
3. 安装了什么新东西
4. 遇到了什么问题
5. 解决了什么问题
6. 有什么待办事项

对话记录：
{conversation_text}

请用中文回复，直接输出总结内容，不需要其他格式。"""

# 调用 Claude Code
env = os.environ.copy()
env['PATH'] = '/opt/homebrew/Cellar/node@22/22.22.0_1/bin:' + env.get('PATH', '')

result = subprocess.run(
    ['echo', prompt],
    capture_output=True, text=True, timeout=10
)

result = subprocess.run(
    ['claude', '--print'],
    input=prompt,
    capture_output=True, text=True, timeout=120,
    env=env
)

summary = result.stdout if result.returncode == 0 else "总结生成失败"

# 生成文档
doc = Document()

# 标题
title = doc.add_heading(f'每日对话总结 - {date_display}', 0)
title.alignment = WD_ALIGN_PARAGRAPH.CENTER

# AI声明
p = doc.add_paragraph()
p.add_run('本文档由AI智能体 Goutry Claw生成').bold = True
doc.add_paragraph()

# 概览
doc.add_heading('概览', level=1)
doc.add_paragraph(f'日期：{date_display}')
doc.add_paragraph(f'对话消息数：{len(messages)} 条')

# 总结内容
doc.add_heading('总结', level=1)

# 逐段添加总结
for para in summary.split('\n'):
    if para.strip():
        doc.add_paragraph(para.strip())

# 保存
output_path = os.path.join(output_dir, f'对话总结_{date_str}.docx')
doc.save(output_path)

print(f"文档已保存: {output_path}")
print(f"消息数: {len(messages)}")
