-- WirePlumber 0.4 (Mint 22): the office's voice never comes back muted or quiet because one line of it once was.
table.insert(stream_defaults.rules, {
  matches = { { { "application.name", "equals", "Agent office" } } },
  apply_properties = { ["state.restore-props"] = false },
})
