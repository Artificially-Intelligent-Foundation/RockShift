# RockShift feature guide

<!-- updatedAt: 2026-12-17 -->

## Overview
<!-- keywords: 功能,介绍,介紹,说明,說明,能做什么,能做什麼,可以做什么,怎么用,怎麼用,使用,是什么,是什麼,overview,capabilities,features,help,what can you do,what is openskydive,how to use,wiki,功能介绍 -->

RockShift provides a command bar and computer-use service. Configure a model provider in Settings > Model, then type or speak a task. The agent reads application state and uses available input tools. API and voice providers may charge for usage.

## Background mode and active mode
<!-- keywords: 后台,後台,背景,前台,前景,焦点,焦點,抢焦点,搶焦點,切到前台,不打断,不打斷,窗口,視窗,background,active,foreground,focus,bring to front,window -->

The native helper can read windows and send some inputs to background applications. Some workflows can take focus or use the physical pointer. A foreground request brings the app forward. Behavior varies by app and operating system.

## Virtual agent cursors
<!-- keywords: 鼠标,滑鼠,光标,游标,游標,看不到鼠标,看不到滑鼠,没有鼠标,沒有滑鼠,虚拟鼠标,虛擬滑鼠,多个鼠标,多個滑鼠,多光标,多游標,cursor,pointer,mouse,cannot see cursor,invisible cursor,missing cursor,companion,act_together -->

The desktop app displays a cursor marker while an agent performs supported actions. It follows resolved action coordinates and disappears after the task. The real mouse may move for workflows that use foreground input.

If no cursor appears, check that a task is running, the desktop app is open, and OpenSkydive Control has Accessibility and Screen Recording permissions. The agent also needs a configured model.

## Multi-agent access and MCP clients
<!-- keywords: mcp,多代理,多客户端,多客戶端,接入,连接,連接,客户端,客戶端,队列,佇列,通道,claude,deepseek,workbuddy,doubao,豆包,grok,opencode,omp,openclaw,hermes,cindy,antigravity,client,queue,lane,multi-agent -->

The service supports MCP clients and uses per-app lanes for requests. On a secured app-hosted installation, the local HTTP service requires per-launch credentials; external MCP clients need separate integration. The command bar cannot use an attached planner while action review is enabled.

## Specialized workflows (Excel, CapCut/剪映, Drawing)
<!-- keywords: excel,表格,图表,圖表,剪映,capcut,时间轴,時間軸,剪辑,剪輯,画画,畫畫,绘图,繪圖,notes,备忘录,備忘錄,paint,画图,畫圖,spreadsheet,timeline,draw,drawing -->

The service includes tools for spreadsheets, timeline operations and drawing. Available actions depend on the app, platform and model. In the secured macOS helper configuration, foreground drawing is unavailable.

## Context hub and memory
<!-- keywords: 上下文中枢,上下文中樞,记忆,記憶,长期记忆,長期記憶,文件索引,檔案索引,隐私,隱私,context hub,memory,file index,recall,privacy -->

The command bar remembers recent work with local times, sites visited and actions taken, so follow-ups such as a site opened last night can be recalled. Settings includes a control to reset this memory. Do not assume a file-indexing or cross-agent memory service is enabled.
