# 第三方源码(site-lisp)

- 修改 site-lisp/ 第三方源码前, 先说明上游项目/版本(文件头 Package-Version/URL 或 git 历史)与本次本地改动范围, 便于后续合并上游.
- 修改第三方源码时保留原有的 lexical-binding, Copyright/SPDX 头部和 ;;;###autoload cookie, 不顺手补齐缺失的 header.
