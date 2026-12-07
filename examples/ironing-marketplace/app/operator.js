// The operator's one screen: the platform settings. Changes apply from the next request.
const SETTINGS_FORM = [
  ["Standard price per piece", "default_price_per_piece"],
  ["Lowest price allowed", "min_price_per_piece"],
  ["Highest price allowed", "max_price_per_piece"],
  ["Pickup fee", "pickup_fee"],
  ["Currency symbol", "currency", "text"],
  ["Fewest pieces per order", "min_pieces"],
  ["Most pieces per order", "max_pieces"],
  ["Open orders per customer", "max_open_orders_per_customer"],
  ["Jobs at once per provider", "max_active_jobs_per_provider"],
  ["Largest radius (km)", "max_radius_km"],
  ["Suggested radius (km)", "default_radius_km"],
  ["Hours to deliver", "turnaround_hours"],
  ["Hours an untaken request stays open", "request_expiry_hours"],
  ["Minutes late before a reminder", "reminder_grace_minutes"],
  ["Time zone", "timezone", "text"],
  ["Support phone", "support_phone", "text"],
  ["Screen refresh (seconds)", "refresh_seconds"],
];

function operatorScreen(main, settings) {
  main.append(formCard("Platform settings",
    SETTINGS_FORM.map(([label, name, type = "number"]) => field(label, name, settings[name], { type, step: "any" })),
    "Save settings", (v) => doing(act("settings/update", v), "Saved. It applies from now.", () => location.reload())));
}
