// lib/utils/sri_lanka_locations.dart
// ─────────────────────────────────────────────────────────────
// Shared list of pickup/drop-off locations used by both
// Publish a Ride and Find a Ride screens, so the two stay in
// sync and passengers/drivers can always pick a matching pair.
//
// Coordinates are approximate town-centre lat/lon, sufficient
// for the route-overlap / detour-distance features the ML
// matching model uses (build_match_features in the backend).
// ─────────────────────────────────────────────────────────────

const Map<String, Map<String, double>> sriLankanLocations = {
  // Western Province (Colombo / Gampaha / Kalutara)
  'Battaramulla':        {'lat': 6.9064, 'lon': 79.9192},
  'Colombo Fort':        {'lat': 6.9344, 'lon': 79.8428},
  'Dehiwala':            {'lat': 6.8553, 'lon': 79.8654},
  'Gampaha':             {'lat': 7.0917, 'lon': 80.0000},
  'Homagama':            {'lat': 6.8437, 'lon': 80.0019},
  'Ja-Ela':              {'lat': 7.0744, 'lon': 79.8917},
  'Kadawatha':           {'lat': 7.0008, 'lon': 79.9515},
  'Kaduwela':            {'lat': 6.9297, 'lon': 79.9897},
  'Kalutara':            {'lat': 6.5854, 'lon': 79.9607},
  'Kelaniya':            {'lat': 7.0010, 'lon': 79.9210},
  'Kottawa':             {'lat': 6.8370, 'lon': 80.0010},
  'Maharagama':          {'lat': 6.8483, 'lon': 79.9264},
  'Malabe':              {'lat': 6.9057, 'lon': 79.9728},
  'Moratuwa':            {'lat': 6.7731, 'lon': 79.8822},
  'Negombo':             {'lat': 7.2083, 'lon': 79.8358},
  'Nugegoda':            {'lat': 6.8731, 'lon': 79.8892},
  'Panadura':            {'lat': 6.7133, 'lon': 79.9026},
  'Peliyagoda':          {'lat': 6.9706, 'lon': 79.8905},
  'Piliyandala':         {'lat': 6.8017, 'lon': 79.9226},
  'Rajagiriya':          {'lat': 6.9100, 'lon': 79.8960},
  'Sri Jayawardenepura': {'lat': 6.9062, 'lon': 79.8916},
  'Wattala':             {'lat': 6.9898, 'lon': 79.8912},

  // Central Province
  'Kandy':               {'lat': 7.2906, 'lon': 80.6337},
  'Matale':              {'lat': 7.4675, 'lon': 80.6234},
  'Nuwara Eliya':        {'lat': 6.9497, 'lon': 80.7891},

  // Southern Province
  'Galle':               {'lat': 6.0535, 'lon': 80.2210},
  'Hambantota':          {'lat': 6.1246, 'lon': 81.1185},
  'Matara':              {'lat': 5.9549, 'lon': 80.5550},

  // Northern Province
  'Jaffna':              {'lat': 9.6615, 'lon': 80.0255},
  'Kilinochchi':         {'lat': 9.3961, 'lon': 80.3982},
  'Mannar':              {'lat': 8.9810, 'lon': 79.9044},
  'Mullaitivu':          {'lat': 9.2671, 'lon': 80.8142},
  'Vavuniya':            {'lat': 8.7514, 'lon': 80.4971},

  // Eastern Province
  'Ampara':              {'lat': 7.2975, 'lon': 81.6747},
  'Batticaloa':          {'lat': 7.7170, 'lon': 81.7000},
  'Trincomalee':         {'lat': 8.5874, 'lon': 81.2152},

  // North Western Province
  'Chilaw':              {'lat': 7.5758, 'lon': 79.7953},
  'Kurunegala':          {'lat': 7.4863, 'lon': 80.3647},
  'Puttalam':            {'lat': 8.0362, 'lon': 79.8283},

  // North Central Province
  'Anuradhapura':        {'lat': 8.3114, 'lon': 80.4037},
  'Polonnaruwa':         {'lat': 7.9403, 'lon': 81.0188},

  // Uva Province
  'Badulla':             {'lat': 6.9934, 'lon': 81.0550},
  'Bandarawela':         {'lat': 6.8333, 'lon': 80.9833},
  'Monaragala':          {'lat': 6.8714, 'lon': 81.3506},

  // Sabaragamuwa Province
  'Kegalle':             {'lat': 7.2513, 'lon': 80.3464},
  'Ratnapura':           {'lat': 6.6828, 'lon': 80.3992},
};
