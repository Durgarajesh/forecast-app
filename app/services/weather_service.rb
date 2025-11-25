# frozen_string_literal: true

##
# = WeatherService
#
# Service Object responsible for fetching weather forecast data from external weather APIs
#
# == Responsibility
# - Fetch current weather conditions
# - Retrieve extended forecast (high/low temperatures)
# - Handle API communication and error scenarios
# - Transform API responses into domain objects
#
# == Design Pattern
# Service Object Pattern - Encapsulates weather API business logic
# Strategy Pattern - Can be extended to support multiple weather API providers
#
# == Usage
#   service = WeatherService.new
#   result = service.fetch_forecast(latitude: 40.7128, longitude: -74.0060)
#   if result.success?
#     puts result.current_temperature
#     puts result.high_temperature
#     puts result.low_temperature
#   end
#
# == Dependencies
# - HTTParty for API communication
# - OpenWeatherMap API (or similar weather data provider)
#
# == Scalability Considerations
# - API key rotation support for high-volume scenarios
# - Rate limiting awareness
# - Multiple provider support (Strategy Pattern)
#
class WeatherService
  include HTTParty
  
  # Base URI for OpenWeatherMap API
  base_uri 'https://api.openweathermap.org/data/2.5'
  
  # Timeout configuration (in seconds)
  default_timeout 5
  
  # Temperature units: 'imperial' (Fahrenheit), 'metric' (Celsius), 'standard' (Kelvin)
  DEFAULT_UNITS = 'imperial'
  
  ##
  # Initialize the weather service
  #
  # @param api_key [String] API key for weather service (defaults to Rails config)
  # @param units [String] Temperature units (imperial/metric/standard)
  #
  def initialize(api_key: nil, units: DEFAULT_UNITS)
    @api_key = api_key || Rails.configuration.x.weather_api_key
    @units = units
  end
  
  ##
  # Fetch weather forecast for given coordinates
  #
  # @param latitude [Float] Geographic latitude
  # @param longitude [Float] Geographic longitude
  # @return [WeatherResult] Result object containing forecast data
  #
  # @example
  #   result = fetch_forecast(latitude: 40.7128, longitude: -74.0060)
  #   result.current_temperature #=> 72.5
  #   result.conditions          #=> "Clear sky"
  #
  def fetch_forecast(latitude:, longitude:)
    # Validate input coordinates
    return build_error_result('Invalid coordinates') unless valid_coordinates?(latitude, longitude)
    
    begin
      # Fetch current weather and forecast data
      current_weather = fetch_current_weather(latitude, longitude)
      forecast_data = fetch_daily_forecast(latitude, longitude)
      
      # Combine and build result
      build_success_result(current_weather, forecast_data)
    rescue HTTParty::Error, SocketError, Timeout::Error => e
      build_error_result("Network error: #{e.message}")
    rescue StandardError => e
      Rails.logger.error("Weather API error: #{e.message}\n#{e.backtrace.join("\n")}")
      build_error_result("Unexpected error occurred")
    end
  end
  
  private
  
  ##
  # Validate latitude and longitude coordinates
  #
  # @param latitude [Float] Latitude value
  # @param longitude [Float] Longitude value
  # @return [Boolean] True if coordinates are valid
  #
  def valid_coordinates?(latitude, longitude)
    return false if latitude.nil? || longitude.nil?
    
    latitude.between?(-90, 90) && longitude.between?(-180, 180)
  end
  
  ##
  # Fetch current weather conditions
  #
  # @param latitude [Float] Geographic latitude
  # @param longitude [Float] Geographic longitude
  # @return [Hash] Parsed API response
  #
  def fetch_current_weather(latitude, longitude)
    response = self.class.get('/weather', query: {
      lat: latitude,
      lon: longitude,
      appid: @api_key,
      units: @units
    })
    
    handle_response(response, 'current weather')
  end
  
  ##
  # Fetch daily forecast data (for high/low temperatures)
  #
  # @param latitude [Float] Geographic latitude
  # @param longitude [Float] Geographic longitude
  # @return [Hash] Parsed API response
  #
  def fetch_daily_forecast(latitude, longitude)
    response = self.class.get('/forecast', query: {
      lat: latitude,
      lon: longitude,
      appid: @api_key,
      units: @units,
      cnt: 8 # Get 8 forecasts (1 day worth of 3-hour intervals)
    })
    
    handle_response(response, 'forecast')
  end
  
  ##
  # Handle API response and check for errors
  #
  # @param response [HTTParty::Response] The API response
  # @param context [String] Context for error messages
  # @return [Hash] Parsed response data
  # @raise [StandardError] If API returns error
  #
  def handle_response(response, context)
    unless response.success?
      error_message = response.parsed_response['message'] rescue 'Unknown error'
      raise StandardError, "#{context} API error (#{response.code}): #{error_message}"
    end
    
    response.parsed_response
  end
  
  ##
  # Build success result from API data
  #
  # @param current_data [Hash] Current weather data
  # @param forecast_data [Hash] Forecast data
  # @return [WeatherResult] Success result object
  #
  def build_success_result(current_data, forecast_data)
    # Extract current conditions
    current_temp = current_data.dig('main', 'temp')
    feels_like = current_data.dig('main', 'feels_like')
    conditions = current_data.dig('weather', 0, 'description')
    icon = current_data.dig('weather', 0, 'icon')
    humidity = current_data.dig('main', 'humidity')
    wind_speed = current_data.dig('wind', 'speed')
    
    # Calculate high/low from forecast data
    temperatures = extract_temperatures_from_forecast(forecast_data)
    
    WeatherResult.new(
      success: true,
      current_temperature: current_temp&.round(1),
      feels_like_temperature: feels_like&.round(1),
      high_temperature: temperatures[:high],
      low_temperature: temperatures[:low],
      conditions: conditions&.capitalize,
      icon_code: icon,
      humidity: humidity,
      wind_speed: wind_speed&.round(1),
      units: unit_symbol,
      timestamp: Time.current
    )
  end
  
  ##
  # Extract high and low temperatures from forecast data
  #
  # @param forecast_data [Hash] Forecast API response
  # @return [Hash] Hash with :high and :low temperatures
  #
  def extract_temperatures_from_forecast(forecast_data)
    temps = forecast_data['list']&.map { |f| f.dig('main', 'temp') }&.compact || []
    
    if temps.any?
      {
        high: temps.max&.round(1),
        low: temps.min&.round(1)
      }
    else
      { high: nil, low: nil }
    end
  end
  
  ##
  # Get temperature unit symbol based on configured units
  #
  # @return [String] Temperature unit symbol
  #
  def unit_symbol
    case @units
    when 'imperial' then '°F'
    when 'metric' then '°C'
    when 'standard' then 'K'
    else '°F'
    end
  end
  
  ##
  # Build error result object
  #
  # @param message [String] Error message
  # @return [WeatherResult] Error result object
  #
  def build_error_result(message)
    WeatherResult.new(
      success: false,
      error_message: message
    )
  end
end

##
# = WeatherResult
#
# Value Object representing the result of a weather forecast operation
#
# == Attributes
# - success: Boolean indicating success/failure
# - current_temperature: Current temperature value
# - feels_like_temperature: "Feels like" temperature
# - high_temperature: Forecasted high temperature
# - low_temperature: Forecasted low temperature
# - conditions: Weather conditions description (e.g., "Clear sky")
# - icon_code: Weather icon code from API
# - humidity: Humidity percentage
# - wind_speed: Wind speed value
# - units: Temperature units symbol
# - timestamp: When the data was retrieved
# - error_message: Error message if operation failed
#
# == Design Pattern
# Value Object Pattern - Immutable object representing weather data
#
class WeatherResult
  attr_reader :success, :current_temperature, :feels_like_temperature,
              :high_temperature, :low_temperature, :conditions, :icon_code,
              :humidity, :wind_speed, :units, :timestamp, :error_message
  
  ##
  # Initialize a new weather result
  #
  # @param attributes [Hash] Result attributes
  #
  def initialize(attributes = {})
    @success = attributes[:success]
    @current_temperature = attributes[:current_temperature]
    @feels_like_temperature = attributes[:feels_like_temperature]
    @high_temperature = attributes[:high_temperature]
    @low_temperature = attributes[:low_temperature]
    @conditions = attributes[:conditions]
    @icon_code = attributes[:icon_code]
    @humidity = attributes[:humidity]
    @wind_speed = attributes[:wind_speed]
    @units = attributes[:units]
    @timestamp = attributes[:timestamp]
    @error_message = attributes[:error_message]
  end
  
  ##
  # Check if weather fetch was successful
  #
  # @return [Boolean]
  #
  def success?
    @success == true
  end
  
  ##
  # Check if weather fetch failed
  #
  # @return [Boolean]
  #
  def failure?
    !success?
  end
  
  ##
  # Get formatted temperature range string
  #
  # @return [String] Temperature range (e.g., "High: 75°F, Low: 60°F")
  #
  def temperature_range
    return nil unless high_temperature && low_temperature
    
    "High: #{high_temperature}#{units}, Low: #{low_temperature}#{units}"
  end
  
  ##
  # Convert result to hash for serialization
  #
  # @return [Hash] Result data as hash
  #
  def to_h
    {
      success: success,
      current_temperature: current_temperature,
      feels_like_temperature: feels_like_temperature,
      high_temperature: high_temperature,
      low_temperature: low_temperature,
      conditions: conditions,
      icon_code: icon_code,
      humidity: humidity,
      wind_speed: wind_speed,
      units: units,
      timestamp: timestamp,
      error_message: error_message
    }
  end
end
