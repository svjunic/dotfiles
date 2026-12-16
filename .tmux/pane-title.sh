#!/bin/sh

# select-pane が対象ペインのパスを展開する。取得できない場合も空にしない。
title='#{?pane_current_path,#{b:pane_current_path},shell}'

case "$1" in
  --empty)
    # resurrect は空タイトルの列を読み飛ばすため、保存前に全セッションを確認する。
    tmux list-panes -a -f '#{==:#{pane_title},}' -F '#{pane_id}' |
      while read -r pane; do
        tmux select-pane -t "$pane" -T "$title"
      done
    ;;
  %*)
    # 手動やアプリで設定済みのタイトルは維持する。
    tmux if-shell -t "$1" -F '#{||:#{==:#{pane_title},},#{==:#{pane_title},#{host}}}' \
      "select-pane -t $1 -T '$title'"
    ;;
esac
