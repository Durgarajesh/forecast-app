# frozen_string_literal: true

##
# = GeocodingService
#
# Service Object responsible for converting human-readable addresses into
# geographic coordinates (latitude/longitude) and extracting zip codes.
#
# == Responsibility
# - Accept address input in various formats
# - Communicate with external geocoding API
# - Parse and normalize location data
# - Extract zip code for caching purposes
#
# == Design Pattern
# Service Object Pattern - Encapsulates business logic for geocoding operations
#
# == Usage
#   service = GeocodingService.new
#   result = service.geocode("1600 Amphitheatre Parkway, Mountain View, CA")
#   if result.success?
#     puts result.latitude
#     puts result.longitude
#     puts result.zip_code
#   end
#
# == Dependencies
# - HTTParty for API communication
# - OpenCage Geocoding API (or similar)
#
# == Error Handling
# Returns a result object with success/failure status and appropriate error messages
#
class GeocodingService
  include HTTParty
  
  # Base URI for OpenCage Geocoding API
  # Alternative APIs: Google Geocoding, Mapbox, etc.
  base_uri 'https://api.opencagedata.com/geocode/v1'
  
  # Timeout configuration for API requests (in seconds)
  default_timeout 5
  
  ##
  # Initialize the geocoding service
  #
  # @param api_key [String] API key for geocoding service (defaults to Rails config)
  #
  def initialize(api_key: nil)
    print("GeocodingService initialized with API key: #{api_key}\n")
    print("Rails ENV key: #{ENV['GEOCODING_API_KEY']}\n")
    @api_key = api_key || ENV['GEOCODING_API_KEY'] || Rails.application.credentials.geocoding_api_key
  end
  
  ##
  # Geocode an address to geographic coordinates and zip code
  #
  # @param address [String] The address to geocode (e.g., "123 Main St, New York, NY")
  # @return [GeocodingResult] Result object containing coordinates and zip code
  #
  # @example
  #   result = geocode("1600 Pennsylvania Avenue NW, Washington, DC")
  #   result.latitude  #=> 38.8977
  #   result.longitude #=> -77.0365
  #   result.zip_code  #=> "20500"
  #
  def geocode(address)
    # Validate input
    return build_error_result('Address cannot be blank') if address.blank?
    
    begin
      # Make API request with proper error handling
      response = self.class.get('/json', query: build_query_params(address))
      
      # Handle API response
      handle_api_response(response)
    rescue HTTParty::Error, SocketError, Timeout::Error => e
      # Network-level errors
      build_error_result("Network error: #{e.message}")
    rescue StandardError => e
      # Unexpected errors
      Rails.logger.error("Geocoding error: #{e.message}\n#{e.backtrace.join("\n")}")
      build_error_result("Unexpected error occurred")
    end
  end
  
  private
  
  ##
  # Build query parameters for API request
  #
  # @param address [String] The address to geocode
  # @return [Hash] Query parameters
  #
  def build_query_params(address)
    {
      q: address,
      key: @api_key,
      no_annotations: 0,
      language: 'en'
    }
  end
  
  ##
  # Handle the API response and extract relevant data
  #
  # @param response [HTTParty::Response] The API response
  # @return [GeocodingResult] Result object
  #
  def handle_api_response(response)
    # Check HTTP status
    unless response.success?
      return build_error_result("API error: #{response.code}")
    end
    
    # Parse response body
    data = response.parsed_response
    
    # Check for results
    if data['results'].blank?
      return build_error_result('Address not found')
    end
    
    # Extract first result (most relevant)
    result = data['results'].first
    
    # Build success result
    build_success_result(result)
  end
  
  ##
  # Extract and build success result from API data
  #
  # @param result [Hash] The geocoding result from API
  # @return [GeocodingResult] Success result object
  #
  def build_success_result(result)
    geometry = result['geometry']
    components = result['components']
    
    GeocodingResult.new(
      success: true,
      latitude: geometry['lat'],
      longitude: geometry['lng'],
      zip_code: extract_zip_code(components),
      formatted_address: result['formatted'],
      city: components['city'] || components['town'] || components['village'],
      state: components['state'],
      country: components['country']
    )
  end
  
  ##
  # Extract zip code from address components
  # Handles various naming conventions (postcode, postal_code, zip_code)
  #
  # @param components [Hash] Address components from API
  # @return [String, nil] Zip code or nil if not found
  #
  def extract_zip_code(components)
    components['postcode'] || 
    components['postal_code'] || 
    components['zip_code'] ||
    'UNKNOWN'
  end
  
  ##
  # Build error result object
  #
  # @param message [String] Error message
  # @return [GeocodingResult] Error result object
  #
  def build_error_result(message)
    GeocodingResult.new(
      success: false,
      error_message: message
    )
  end
end

##
# = GeocodingResult
#
# Value Object representing the result of a geocoding operation
#
# == Attributes
# - success: Boolean indicating success/failure
# - latitude: Geographic latitude
# - longitude: Geographic longitude
# - zip_code: Postal/ZIP code
# - formatted_address: Human-readable formatted address
# - city: City name
# - state: State/province name
# - country: Country name
# - error_message: Error message if operation failed
#
# == Design Pattern
# Value Object Pattern - Immutable object representing a result
#
class GeocodingResult
  attr_reader :success, :latitude, :longitude, :zip_code, :formatted_address,
              :city, :state, :country, :error_message
  
  ##
  # Initialize a new geocoding result
  #
  # @param attributes [Hash] Result attributes
  #
  def initialize(attributes = {})
    @success = attributes[:success]
    @latitude = attributes[:latitude]
    @longitude = attributes[:longitude]
    @zip_code = attributes[:zip_code]
    @formatted_address = attributes[:formatted_address]
    @city = attributes[:city]
    @state = attributes[:state]
    @country = attributes[:country]
    @error_message = attributes[:error_message]
  end
  
  ##
  # Check if geocoding was successful
  #
  # @return [Boolean]
  #
  def success?
    @success == true
  end
  
  ##
  # Check if geocoding failed
  #
  # @return [Boolean]
  #
  def failure?
    !success?
  end
  
  ##
  # Get coordinates as a hash
  #
  # @return [Hash] Latitude and longitude
  #
  def coordinates
    { latitude: @latitude, longitude: @longitude }
  end
end
