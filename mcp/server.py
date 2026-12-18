#!/usr/bin/env python3
"""Guwen 書庫的 MCP server（stdio），只提供 add_document 一個工具。

只用標準函式庫：MCP 的 stdio 傳輸就是一行一則 JSON-RPC 2.0 訊息。

新增方式是在書庫的 documents/ 放入 <id>.json；執行中的 App 會監看該資料夾並自動載入。
檔案格式須與 Guwen/Core/Engine/LibraryStore.swift 的 DocumentFile 一致，
文字正規化須與 Guwen/Core/Engine/TextImporter.swift 的 make(title:text:) 一致。

書庫位置預設為 ~/Library/Application Support/Guwen，可用環境變數 GUWEN_LIBRARY_DIR 覆寫（測試用）。
"""

import json
import os
import sys
import time
import uuid

PROTOCOL_VERSION = "2025-06-18"
# Foundation 的 Date 預設以 2001-01-01 起算的秒數編碼。
APPLE_EPOCH_OFFSET = 978307200

LIBRARY_DIR = os.environ.get(
    "GUWEN_LIBRARY_DIR",
    os.path.expanduser("~/Library/Application Support/Guwen"),
)

ADD_DOCUMENT = {
    "name": "add_document",
    "description": "在 Guwen（古文筆記）書庫新增一篇文獻。App 執行中也會即時出現在書架上。"
    "原文中單獨成行的「第一章」、「第三節　某某」、「卷二」或 Markdown 標題會被當成章節。",
    "inputSchema": {
        "type": "object",
        "properties": {
            "title": {"type": "string", "description": "篇名，可為空字串。"},
            "text": {"type": "string", "description": "原文全文。匯入後不可修改。"},
        },
        "required": ["title", "text"],
    },
}


class ToolError(Exception):
    """工具執行失敗：以 isError 結果回報給模型。"""


class MethodNotFound(Exception):
    pass


def normalize(text):
    """與 TextImporter.make(title:text:) 相同：統一換行、移除 BOM。"""
    return text.replace("\r\n", "\n").replace("\r", "\n").replace("﻿", "")


def existing_titles(documents_dir):
    titles = []
    for name in os.listdir(documents_dir):
        if name.startswith(".") or not name.endswith(".json"):
            continue
        try:
            with open(os.path.join(documents_dir, name), encoding="utf-8") as f:
                titles.append(json.load(f).get("title", ""))
        except (OSError, ValueError):
            pass
    return titles


def add_document(title, text):
    if not isinstance(title, str) or not isinstance(text, str):
        raise ToolError("title 與 text 必須是字串。")
    title = title.strip()
    text = normalize(text)
    if not text.strip():
        raise ToolError("沒有可匯入的文字。")

    documents_dir = os.path.join(LIBRARY_DIR, "documents")
    legacy = os.path.join(LIBRARY_DIR, "library.json")
    if not os.path.isdir(documents_dir) and os.path.exists(legacy):
        # 舊版 App 的單檔書庫尚未遷移；此時建立 documents/ 會讓新版 App 略過遷移。
        raise ToolError("書庫仍是舊格式（library.json）。請先開啟新版 Guwen 完成遷移後再新增。")
    os.makedirs(documents_dir, exist_ok=True)

    duplicate = title and title in existing_titles(documents_dir)

    doc_id = str(uuid.uuid4()).upper()  # 與 Swift UUID.uuidString 相同的大寫格式
    payload = {
        "id": doc_id,
        "title": title,
        "rawText": text,
        "createdAt": time.time() - APPLE_EPOCH_OFFSET,
    }
    # 先寫隱藏暫存檔再改名，App 不會讀到寫到一半的檔案。
    tmp = os.path.join(documents_dir, f".{doc_id}.json.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, os.path.join(documents_dir, f"{doc_id}.json"))

    message = f"已新增「{title or '（無篇名）'}」，共 {len(text)} 字（id: {doc_id}）。"
    if duplicate:
        message += "\n注意：書庫中已有同名文獻。"
    return message


def handle(request):
    method = request.get("method")
    params = request.get("params") or {}

    if method == "initialize":
        return {
            "protocolVersion": params.get("protocolVersion", PROTOCOL_VERSION),
            "capabilities": {"tools": {}},
            "serverInfo": {"name": "guwen", "version": "0.1.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [ADD_DOCUMENT]}
    if method == "tools/call":
        if params.get("name") != "add_document":
            raise MethodNotFound(f"未知的工具：{params.get('name')}")
        args = params.get("arguments") or {}
        try:
            text = add_document(args.get("title", ""), args.get("text"))
            return {"content": [{"type": "text", "text": text}]}
        except (ToolError, OSError) as e:
            return {"content": [{"type": "text", "text": str(e)}], "isError": True}
    raise MethodNotFound(f"Method not found: {method}")


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            request = json.loads(line)
        except ValueError:
            send({"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Parse error"}})
            continue
        if "id" not in request:
            continue  # 通知（如 notifications/initialized）不需回應
        try:
            response = {"jsonrpc": "2.0", "id": request["id"], "result": handle(request)}
        except MethodNotFound as e:
            response = {"jsonrpc": "2.0", "id": request["id"], "error": {"code": -32601, "message": str(e)}}
        except Exception as e:  # noqa: BLE001 — 回報錯誤，不讓 server 結束
            response = {"jsonrpc": "2.0", "id": request["id"], "error": {"code": -32603, "message": str(e)}}
        send(response)


def send(message):
    sys.stdout.write(json.dumps(message, ensure_ascii=False) + "\n")
    sys.stdout.flush()


if __name__ == "__main__":
    main()
