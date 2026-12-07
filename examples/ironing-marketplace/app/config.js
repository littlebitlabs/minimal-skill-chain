// What a developer may change without touching the code. Everything a person tunes while the app runs
// (prices, limits, hours) is in the database, not here.
const CONFIG = {
  // sample people, as seeded by db/seed.sql
  people: [
    { id: "cara", role: "customer" }, { id: "carl", role: "customer" },
    { id: "cleo", role: "customer" }, { id: "cody", role: "customer" },
    { id: "pia", role: "provider" }, { id: "paul", role: "provider" }, { id: "priya", role: "provider" },
    { id: "omar", role: "operator" },
  ],
  // ready-made places, so nobody has to type coordinates
  spots: [
    { name: "Lake Road", lat: 12.97, lng: 77.59 },
    { name: "Garden Lane", lat: 12.976, lng: 77.59 },
    { name: "East Street", lat: 12.97, lng: 77.66 },
    { name: "South Park", lat: 12.93, lng: 77.59 },
  ],
};
