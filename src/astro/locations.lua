-- Preset observing locations. Latitude and longitude in degrees (north and east positive),
-- standard UTC offset in hours, and a daylight saving rule from time.lua.
return {
  { name = 'San Francisco', latitude = 37.7749, longitude = -122.4194, offset = -8, dst = 'us' },
  { name = 'Chicago', latitude = 41.8781, longitude = -87.6298, offset = -6, dst = 'us' },
  { name = 'New York', latitude = 40.7128, longitude = -74.0060, offset = -5, dst = 'us' },
  { name = 'Honolulu', latitude = 21.3069, longitude = -157.8583, offset = -10 },
  { name = 'Mexico City', latitude = 19.4326, longitude = -99.1332, offset = -6 },
  { name = 'Quito', latitude = -0.1807, longitude = -78.4678, offset = -5 },
  { name = 'Buenos Aires', latitude = -34.6037, longitude = -58.3816, offset = -3 },
  { name = 'Reykjavik', latitude = 64.1466, longitude = -21.9426, offset = 0 },
  { name = 'London', latitude = 51.5074, longitude = -0.1278, offset = 0, dst = 'eu' },
  { name = 'Paris', latitude = 48.8566, longitude = 2.3522, offset = 1, dst = 'eu' },
  { name = 'Nairobi', latitude = -1.2921, longitude = 36.8219, offset = 3 },
  { name = 'Cape Town', latitude = -33.9249, longitude = 18.4241, offset = 2 },
  { name = 'Delhi', latitude = 28.6139, longitude = 77.2090, offset = 5.5 },
  { name = 'Tokyo', latitude = 35.6762, longitude = 139.6503, offset = 9 },
  { name = 'Sydney', latitude = -33.8688, longitude = 151.2093, offset = 10, dst = 'au' },
  { name = 'Auckland', latitude = -36.8509, longitude = 174.7645, offset = 12, dst = 'nz' }
}
