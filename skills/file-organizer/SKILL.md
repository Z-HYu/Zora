---
name: file-organizer
description: 根据粘贴的文件清单生成分类建议，不访问或移动文件。
license: MIT
compatibility: macos, windows, linux
metadata:
  display-name: File Organizer
  version: "0.2.0"
  author: zora
  triggers: "organize files, 整理文件, 清理 downloads, 归档文件, 整理Downloads"
---

# File Organizer

1. **Infer Target Directory** only from the file list pasted by the user. If there is no list, ask for one.
2. Group the supplied names by type or requested category. Show proposed source and destination names, highlighting collisions and uncertain items.
3. Return a reviewable plan in the user's language. Never read, move, overwrite or delete files. Explain that no files have been changed.
