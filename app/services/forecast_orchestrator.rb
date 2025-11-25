# frozen_string_literal: true

##
# = ForecastOrchestrator
#
# Orchestrator Service that coordinates the entire weather forecast retrieval process
#
# == Responsibility
# - Coordinate geocoding and weather services
# - Manage caching strategy (30-minute cache by zip code)
# - Provide unified interface for forecast operations
# - Track cache hit/miss for performance monitoring
#
# == Design Pattern
# Facade Pattern - Provides simplified interface to complex subsystem
# Service Object Pattern - Encapsulates business logic
#
# == Workflow
# 1. Receive address input
# 2. Check cache for existing forecast by zip code
# 3. If cache miss:
#    a. Geocode address to coordinates and zip code
#    b. Fetch weather forecast
#    c. Cache result for 30 minutes
# 4. Return forecast with cache status indicator
#
# == Usage
#   orchestrator = ForecastOrchestrator.new
#   result = orchestrator.get_forecast("123 Main St, New York, NY")
#   
#   if result.success?
#     puts "Temperature: #{result.weather.current_temperature}"
#     puts "Cached: #{result.from_cache?}"
#   end
#
# == Scalability Considerations
# - Cache reduces API calls and improves response time
# - Zip code-based caching allows location sharing (same zip = same cache)
# - Cache expiration prevents stale data
# - Can be extended to support cache warming for popular locations
#
class ForecastOrchestrator
  # Cache expiration time (30 minutes as per requirements)
  CACHE_DURATION = 30.minutes
  
  # Cache key prefix for namespacing
  CACHE_KEY_PREFIX = 'weather_forecast'
  
  ##
  # Initialize the orchestrator with required services
  #
  # @param geocoding_service [GeocodingService] Service for address geocoding
  # @param weather_service [WeatherService] Service for weather data
  # @param cache_store [ActiveSupport::Cache::Store] Rails cache store
  #
  def initialize(
    geocoding_service: GeocodingService.new,
    weather_service: WeatherService.new,
    cache_store: Rails.cache
  )
    @geocoding_service = geocoding_service
    @weather_service = weather_service
    @cache_store = cache_store
  end
  
  ##
  # Get weather forecast for a given address
  #
  # This is the main entry point for forecast operations.
  # Orchestrates geocoding, caching, and weather retrieval.
  #
  # @param address [String] The address to get forecast for
  # @return [ForecastResult] Combined result with weather and metadata
  #
  # @example
  #   result = get_forecast("1600 Pennsylvania Ave, Washington, DC")
  #   puts result.weather.current_temperature
  #   puts "From cache: #{result.from_cache?}"
  #
  def get_forecast(address)
    # Validate input
    return build_error_result('Address is required') if address.blank?
    
    # Step 1: Geocode the address
    geocoding_result = @geocoding_service.geocode(address)
    
    if geocoding_result.failure?
      return build_error_result(geocoding_result.error_message)
    end
    
    # Step 2: Check cache using zip code as key
    zip_code = geocoding_result.zip_code
    cached_weather = fetch_from_cache(zip_code)
    
    if cached_weather
      # Cache hit - return cached data with indicator
      return build_success_result(
        geocoding: geocoding_result,
        weather: cached_weather,
        from_cache: true
      )
    end
    
    # Step 3: Cache miss - fetch fresh weather data
    weather_result = @weather_service.fetch_forecast(
      latitude: geocoding_result.latitude,
      longitude: geocoding_result.longitude
    )
    
    if weather_result.failure?
      return build_error_result(weather_result.error_message)
    end
    
    # Step 4: Store in cache for future requests
    store_in_cache(zip_code, weather_result)
    
    # Return result with cache miss indicator
    build_success_result(
      geocoding: geocoding_result,
      weather: weather_result,
      from_cache: false
    )
  rescue StandardError => e
    # Catch-all for unexpected errors
    Rails.logger.error("Forecast orchestration error: #{e.message}\n#{e.backtrace.join("\n")}")
    build_error_result('An unexpected error occurred')
  end
  
  ##
  # Clear cache for a specific zip code
  # Useful for cache invalidation or manual refresh
  #
  # @param zip_code [String] Zip code to clear from cache
  # @return [Boolean] True if cache was cleared
  #
  def clear_cache(zip_code)
    cache_key = build_cache_key(zip_code)
    @cache_store.delete(cache_key)
  end
  
  ##
  # Clear all weather forecast caches
  # Useful for maintenance or data refresh operations
  #
  # @return [Boolean] True if successful
  #
  def clear_all_caches
    # Note: This implementation depends on cache store supporting pattern deletion
    # For production, consider using Redis SCAN with pattern matching
    @cache_store.delete_matched("#{CACHE_KEY_PREFIX}:*")
  rescue NotImplementedError
    # Some cache stores don't support pattern deletion
    Rails.logger.warn("Cache store does not support pattern deletion")
    false
  end
  
  private
  
  ##
  # Fetch weather data from cache
  #
  # @param zip_code [String] Zip code to use as cache key
  # @return [WeatherResult, nil] Cached weather data or nil if not found
  #
  def fetch_from_cache(zip_code)
    cache_key = build_cache_key(zip_code)
    cached_data = @cache_store.read(cache_key)
    
    # Deserialize cached data back to WeatherResult object
    cached_data ? deserialize_weather_result(cached_data) : nil
  end
  
  ##
  # Store weather data in cache
  #
  # @param zip_code [String] Zip code to use as cache key
  # @param weather_result [WeatherResult] Weather data to cache
  # @return [Boolean] True if successfully cached
  #
  def store_in_cache(zip_code, weather_result)
    cache_key = build_cache_key(zip_code)
    
    # Serialize weather result to hash for caching
    serialized_data = serialize_weather_result(weather_result)
    
    # Store with expiration time
    @cache_store.write(cache_key, serialized_data, expires_in: CACHE_DURATION)
  end
  
  ##
  # Build cache key for zip code
  #
  # @param zip_code [String] Zip code
  # @return [String] Cache key
  #
  def build_cache_key(zip_code)
    # Normalize zip code (remove spaces, convert to uppercase)
    normalized_zip = zip_code.to_s.strip.upcase
    "#{CACHE_KEY_PREFIX}:#{normalized_zip}"
  end
  
  ##
  # Serialize WeatherResult object for caching
  #
  # @param weather_result [WeatherResult] Weather result to serialize
  # @return [Hash] Serialized data
  #
  def serialize_weather_result(weather_result)
    weather_result.to_h
  end
  
  ##
  # Deserialize cached data back to WeatherResult object
  #
  # @param cached_data [Hash] Cached weather data
  # @return [WeatherResult] Weather result object
  #
  def deserialize_weather_result(cached_data)
    WeatherResult.new(cached_data.symbolize_keys)
  end
  
  ##
  # Build success result
  #
  # @param geocoding [GeocodingResult] Geocoding result
  # @param weather [WeatherResult] Weather result
  # @param from_cache [Boolean] Whether data came from cache
  # @return [ForecastResult] Combined result
  #
  def build_success_result(geocoding:, weather:, from_cache:)
    ForecastResult.new(
      success: true,
      geocoding: geocoding,
      weather: weather,
      from_cache: from_cache
    )
  end
  
  ##
  # Build error result
  #
  # @param message [String] Error message
  # @return [ForecastResult] Error result
  #
  def build_error_result(message)
    ForecastResult.new(
      success: false,
      error_message: message
    )
  end
end

##
# = ForecastResult
#
# Value Object representing the complete result of a forecast operation
#
# == Attributes
# - success: Boolean indicating success/failure
# - geocoding: GeocodingResult with location data
# - weather: WeatherResult with forecast data
# - from_cache: Boolean indicating if data was retrieved from cache
# - error_message: Error message if operation failed
#
# == Design Pattern
# Value Object Pattern - Immutable object containing all forecast data
#
class ForecastResult
  attr_reader :success, :geocoding, :weather, :from_cache, :error_message
  
  ##
  # Initialize a new forecast result
  #
  # @param attributes [Hash] Result attributes
  #
  def initialize(attributes = {})
    @success = attributes[:success]
    @geocoding = attributes[:geocoding]
    @weather = attributes[:weather]
    @from_cache = attributes[:from_cache] || false
    @error_message = attributes[:error_message]
  end
  
  ##
  # Check if forecast operation was successful
  #
  # @return [Boolean]
  #
  def success?
    @success == true
  end
  
  ##
  # Check if forecast operation failed
  #
  # @return [Boolean]
  #
  def failure?
    !success?
  end
  
  ##
  # Check if data was retrieved from cache
  #
  # @return [Boolean]
  #
  def from_cache?
    @from_cache == true
  end
  
  ##
  # Get cache status as human-readable string
  #
  # @return [String] Cache status message
  #
  def cache_status
    from_cache? ? 'Data retrieved from cache' : 'Fresh data fetched'
  end
  
  ##
  # Get location display name
  #
  # @return [String, nil] Formatted location name
  #
  def location_name
    return nil unless geocoding
    
    [geocoding.city, geocoding.state].compact.join(', ')
  end
end
