-- Preset observing locations. Latitude and longitude in degrees (north and east positive),
-- standard UTC offset in hours, and a daylight saving rule from time.lua.
return {
  { name = 'San Francisco', latitude = 37.7749, longitude = -122.4194, offset = -8, dst = 'us' },
  { name = 'New York', latitude = 40.7128, longitude = -74.0060, offset = -5, dst = 'us' },
  { name = 'Honolulu', latitude = 21.3069, longitude = -157.8583, offset = -10 },
  { name = 'London', latitude = 51.5074, longitude = -0.1278, offset = 0, dst = 'eu' },
  { name = 'Reykjavik', latitude = 64.1466, longitude = -21.9426, offset = 0 },
  { name = 'Tokyo', latitude = 35.6762, longitude = 139.6503, offset = 9 },
  { name = 'Quito', latitude = -0.1807, longitude = -78.4678, offset = -5 },
  { name = 'Cape Town', latitude = -33.9249, longitude = 18.4241, offset = 2 },
  { name = 'Sydney', latitude = -33.8688, longitude = 151.2093, offset = 10, dst = 'au' }
}
