#!/usr/bin/env python3
"""
Google Docs Writer - 简化版
支持读取和写入 Google Docs
"""

import argparse
import os
import sys
import subprocess
import json

DOCS_API = 'https://docs.googleapis.com/v1'

def check_gog():
    """检查 gog 是否安装"""
    try:
        subprocess.run(['gog', '--version'],
                      capture_output=True, timeout=5)
        return True
    except FileNotFoundError:
        print("❌ gog 未安装")
        print("请运行: brew install steipete/tap/gogcli")
        return False

def check_auth():
    """检查是否已授权"""
    try:
        result = subprocess.run(
            ['gog', 'auth', 'status', '--services', 'docs'],
            capture_output=True, text=True, timeout=10
        )
        if 'docs' in result.stdout.lower():
            return True
        return False
    except:
        return False

def get_google_token():
    """从 gog 获取 Google 访问令牌"""
    try:
        # 尝试从 gog 配置获取 token
        config_dir = os.path.expanduser('~/.config/gog')
        token_file = os.path.join(config_dir, 'token.json')

        if os.path.exists(token_file):
            with open(token_file, 'r') as f:
                data = json.load(f)
                return data.get('access_token')

        # 尝试其他可能的位置
        alt_file = os.path.expanduser('~/.gog/token.json')
        if os.path.exists(alt_file):
            with open(alt_file, 'r') as f:
                data = json.load(f)
                return data.get('access_token')

        return None
    except Exception as e:
        print(f"获取 token 失败: {e}")
        return None

def read_doc(doc_id):
    """读取文档"""
    result = subprocess.run(
        ['gog', 'docs', 'cat', doc_id],
        capture_output=True, text=True, timeout=30
    )
    if result.returncode == 0:
        return result.stdout
    print(f"读取失败: {result.stderr}")
    return None

def write_doc_gog(doc_id, content, mode):
    """通过 gog + 外部工具写入"""
    print("⚠️ gog 不支持原地编辑文档")
    print("\n可选方案:")
    print("1. 使用 Google Docs API (需要配置 OAuth)")
    print("2. 复制内容创建新文档")
    print("3. 手动在 Google Docs 中编辑")
    return False

def write_doc_api(doc_id, content, mode):
    """使用 Google Docs API 写入"""
    try:
        from google.auth.transport.requests import Request
        from google.oauth2.credentials import Credentials
        from googleapiclient.discovery import build
    except ImportError:
        print("📦 正在安装 Google API 客户端...")
        subprocess.run([sys.executable, '-m', 'pip', 'install',
                      'google-api-python-client', '-q'], check=True)
        from google.auth.transport.requests import Request
        from google.oauth2.credentials import Credentials
        from googleapiclient.discovery import build

    # 加载凭证
    creds = None
    creds_file = os.path.expanduser('~/.google-docs-credentials.json')

    if os.path.exists(creds_file):
        creds = Credentials.from_authorized_user_file(creds_file)

    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
            with open(creds_file, 'w') as f:
                f.write(creds.to_json())
        else:
            print("❌ 需要配置 Google OAuth 凭证")
            print(f"\n请创建 {creds_file}")
            print("或运行: gog auth add <your-email> --services docs")
            return False

    # 调用 API
    try:
        service = build('docs', 'v1', credentials=creds)

        if mode == 'append':
            # 获取文档末尾位置
            doc = service.documents().get(documentId=doc_id).execute()
            end_index = doc.get('body', {}).get('content', [])[-1].get('endIndex', 1)

            requests = [{
                'insertText': {
                    'location': {'index': end_index - 1},
                    'text': content
                }
            }]
        else:
            # 覆盖模式 - 删除所有内容然后插入
            doc = service.documents().get(documentId=doc_id).execute()
            end_index = doc.get('body', {}).get('content', [])[-1].get('endIndex', 1)

            # 先删除所有内容
            requests = [
                {
                    'deleteContentRange': {
                        'range': {
                            'startIndex': 1,
                            'endIndex': end_index - 1
                        }
                    }
                },
                {
                    'insertText': {
                        'location': {'index': 1},
                        'text': content
                    }
                }
            ]

        service.documents().batchUpdate(
            documentId=doc_id,
            body={'requests': requests}
        ).execute()

        return True
    except Exception as e:
        print(f"❌ API 调用失败: {e}")
        return False

def main():
    parser = argparse.ArgumentParser(description='Google Docs Writer')
    parser.add_argument('--id', help='Google Docs 文档 ID')
    parser.add_argument('--content', help='要写入的内容')
    parser.add_argument('--mode', choices=['overwrite', 'append'], default='overwrite')
    parser.add_argument('--read', action='store_true', help='读取文档内容')

    args = parser.parse_args()

    # 检查 gog
    if not check_gog():
        sys.exit(1)

    # 读取模式
    if args.read:
        if not args.id:
            print("❌ 需要指定 --id")
            sys.exit(1)
        content = read_doc(args.id)
        if content:
            print("\n" + "="*50)
            print(content)
            print("="*50)
        sys.exit(0)

    # 写入模式
    if not args.id or not args.content:
        print("❌ 需要指定 --id 和 --content")
        print("\n用法:")
        print("  读取: google-docs-write.sh --read --id <doc_id>")
        print("  写入: google-docs-write.sh --id <doc_id> --content '内容'")
        print("  追加: google-docs-write.sh --id <doc_id> --content '内容' --mode append")
        sys.exit(1)

    print(f"📝 正在{'覆盖' if args.mode == 'overwrite' else '追加'}文档 {args.id}...")

    # 尝试使用 API 写入
    if write_doc_api(args.id, args.content, args.mode):
        print("✅ 写入成功!")
    else:
        print("❌ 写入失败")

if __name__ == '__main__':
    main()
