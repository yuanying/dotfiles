-- Rex config, migrated from tmux, Herdr and Ghostty.

-- Match both the unshifted character and the physical US bracket key.
rex.bind("cmd+shift+]", "client.tab.next")
rex.bind("cmd+shift+[", "client.tab.previous")
rex.bind("cmd+shift+[BracketRight]", "client.tab.next")
rex.bind("cmd+shift+[BracketLeft]", "client.tab.previous")

-- tmux (~/.tmux.conf), prefix ctrl+q
rex.bind("ctrl+q>ctrl+q", "pane.send_key", { key = "ctrl+q" })
rex.bind("ctrl+q>r", "client.config.reload")
rex.bind("ctrl+q>v", "pane.split", { direction = "right" })
rex.bind("ctrl+q>s", "pane.split", { direction = "down" })
rex.bind("ctrl+q>=", "pane.balance")
rex.bind("ctrl+q>shift+\\", "pane.balance")
rex.bind("ctrl+q>shift+j", "pane.resize", { amount = 10, direction = "down" })
rex.bind("ctrl+q>shift+k", "pane.resize", { amount = 10, direction = "up" })
rex.bind("ctrl+q>shift+h", "pane.resize", { amount = 10, direction = "left" })
rex.bind("ctrl+q>shift+l", "pane.resize", { amount = 10, direction = "right" })
rex.bind("ctrl+q>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+q>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+q>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+q>l", "pane.focus", { direction = "right" })

-- Copy mode: enter with prefix+[ as in tmux.
rex.bind("ctrl+q>[", "pane.copy_mode.enter")
