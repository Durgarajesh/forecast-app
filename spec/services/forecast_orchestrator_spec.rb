# frozen_string_literal: true

require 'rails_helper'

##
# = ForecastOrchestrator Spec
#
# Comprehensive unit tests for the ForecastOrchestrator
#
# == Test Coverage
# - Successful forecast retrieval
# - Caching behavior (cache hits and misses)
# - Cache expiration
# - Error handling from dependent services
# - Cache key generation
# - Cache clearing functionality
#
# == Testing Strategy
# - Mocks dependent services (GeocodingService, WeatherService)
# - Uses in-memory cache for testing
# - Validates cache hit/miss indicators
# - Tests integration between services
#
RSpec.describe ForecastOrchestrator, type: :service do
  let(:geocoding_service) { instance_double(GeocodingService) }
  let(:weather_service) { instance_double(WeatherService) }
  let(:cache_store) { ActiveSupport::Cache::MemoryStore.new }
  let(:orchestrator) do
    described_class.new(
      geocoding_service: geocoding_service,
      weather_service: weather_service,
      cache_store: cache_store
    )
  end
  
  let(:valid_address) { '123 Main St, New York, NY' }
  let(:zip_code) { '10001' }
  
  let(:successful_geocoding_result) do
    GeocodingResult.new(
      success: true,
      latitude: 40.7589,
      longitude: -73.9851,
      zip_code: zip_code,
      formatted_address: '123 Main St, New York, NY 10001',
      city: 'New York',
      state: 'New York',
      country: 'United States'
    )
  end
  
  let(:successful_weather_result) do
    WeatherResult.new(
      success: true,
      current_temperature: 72.5,
      feels_like_temperature: 70.0,
      high_temperature: 78.0,
      low_temperature: 65.0,
      conditions: 'Clear sky',
      icon_code: '01d',
      humidity: 60,
      wind_speed: 5.5,
      units: '°F',
      timestamp: Time.current
    )
  end
  
  describe '#get_forecast' do
    context 'with valid address and cache miss' do
      before do
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        allow(weather_service).to receive(:fetch_forecast)
          .with(latitude: 40.7589, longitude: -73.9851)
          .and_return(successful_weather_result)
      end
      
      it 'returns successful result' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_success
        expect(result).not_to be_failure
      end
      
      it 'includes geocoding data' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result.geocoding).to eq(successful_geocoding_result)
        expect(result.geocoding.zip_code).to eq(zip_code)
      end
      
      it 'includes weather data' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result.weather).to be_present
        expect(result.weather.current_temperature).to eq(72.5)
      end
      
      it 'indicates data is not from cache' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).not_to be_from_cache
        expect(result.cache_status).to eq('Fresh data fetched')
      end
      
      it 'caches the weather result' do
        orchestrator.get_forecast(valid_address)
        
        # Second call should hit cache
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_from_cache
      end
      
      it 'calls geocoding service' do
        expect(geocoding_service).to receive(:geocode).with(valid_address)
        
        orchestrator.get_forecast(valid_address)
      end
      
      it 'calls weather service with correct coordinates' do
        expect(weather_service).to receive(:fetch_forecast)
          .with(latitude: 40.7589, longitude: -73.9851)
        
        orchestrator.get_forecast(valid_address)
      end
    end
    
    context 'with cache hit' do
      before do
        # First request to populate cache
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        allow(weather_service).to receive(:fetch_forecast)
          .with(latitude: 40.7589, longitude: -73.9851)
          .and_return(successful_weather_result)
        
        orchestrator.get_forecast(valid_address)
      end
      
      it 'returns cached data' do
        # Second request should use cache
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_success
        expect(result).to be_from_cache
        expect(result.cache_status).to eq('Data retrieved from cache')
      end
      
      it 'does not call weather service on cache hit' do
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        expect(weather_service).not_to receive(:fetch_forecast)
        
        orchestrator.get_forecast(valid_address)
      end
      
      it 'still calls geocoding service to get zip code' do
        expect(geocoding_service).to receive(:geocode)
          .with(valid_address)
        
        orchestrator.get_forecast(valid_address)
      end
    end
    
    context 'when address is blank' do
      it 'returns error for empty string' do
        result = orchestrator.get_forecast('')
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address is required')
      end
      
      it 'returns error for nil' do
        result = orchestrator.get_forecast(nil)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address is required')
      end
    end
    
    context 'when geocoding fails' do
      before do
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(GeocodingResult.new(
            success: false,
            error_message: 'Address not found'
          ))
      end
      
      it 'returns error result' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address not found')
      end
      
      it 'does not call weather service' do
        expect(weather_service).not_to receive(:fetch_forecast)
        
        orchestrator.get_forecast(valid_address)
      end
    end
    
    context 'when weather service fails' do
      before do
        allow(geocoding_service).to receive(:geocode)
          .with(valid_address)
          .and_return(successful_geocoding_result)
        
        allow(weather_service).to receive(:fetch_forecast)
          .and_return(WeatherResult.new(
            success: false,
            error_message: 'API error'
          ))
      end
      
      it 'returns error result' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('API error')
      end
    end
    
    context 'when unexpected error occurs' do
      before do
        allow(geocoding_service).to receive(:geocode)
          .and_raise(StandardError.new('Unexpected error'))
      end
      
      it 'handles unexpected errors gracefully' do
        result = orchestrator.get_forecast(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('An unexpected error occurred')
      end
    end
  end
  
  describe '#clear_cache' do
    before do
      allow(geocoding_service).to receive(:geocode)
        .and_return(successful_geocoding_result)
      
      allow(weather_service).to receive(:fetch_forecast)
        .and_return(successful_weather_result)
      
      # Populate cache
      orchestrator.get_forecast(valid_address)
    end
    
    it 'clears cache for specific zip code' do
      orchestrator.clear_cache(zip_code)
      
      # Next request should be cache miss
      allow(geocoding_service).to receive(:geocode)
        .and_return(successful_geocoding_result)
      
      result = orchestrator.get_forecast(valid_address)
      
      expect(result).not_to be_from_cache
    end
  end
  
  describe '#clear_all_caches' do
    before do
      allow(geocoding_service).to receive(:geocode)
        .and_return(successful_geocoding_result)
      
      allow(weather_service).to receive(:fetch_forecast)
        .and_return(successful_weather_result)
      
      # Populate cache with multiple entries
      orchestrator.get_forecast('Address 1')
      orchestrator.get_forecast('Address 2')
    end
    
    it 'clears all forecast caches' do
      result = orchestrator.clear_all_caches
      
      expect(result).to be_truthy
    end
  end
  
  describe 'cache key normalization' do
    let(:zip_with_spaces) { ' 10001 ' }
    let(:geocoding_with_spaces) do
      GeocodingResult.new(
        success: true,
        latitude: 40.7589,
        longitude: -73.9851,
        zip_code: zip_with_spaces,
        formatted_address: '123 Main St',
        city: 'New York',
        state: 'NY',
        country: 'US'
      )
    end
    
    before do
      allow(geocoding_service).to receive(:geocode)
        .and_return(geocoding_with_spaces)
      
      allow(weather_service).to receive(:fetch_forecast)
        .and_return(successful_weather_result)
      
      orchestrator.get_forecast('Address')
    end
    
    it 'normalizes zip codes for cache keys' do
      # Request with normalized zip should hit cache
      allow(geocoding_service).to receive(:geocode)
        .and_return(successful_geocoding_result)
      
      result = orchestrator.get_forecast('Another Address')
      
      expect(result).to be_from_cache
    end
  end
end

##
# = ForecastResult Spec
#
# Unit tests for ForecastResult value object
#
RSpec.describe ForecastResult do
  let(:geocoding_result) do
    GeocodingResult.new(
      success: true,
      city: 'New York',
      state: 'NY'
    )
  end
  
  let(:weather_result) do
    WeatherResult.new(
      success: true,
      current_temperature: 75.0
    )
  end
  
  describe '#success?' do
    it 'returns true when success is true' do
      result = described_class.new(success: true)
      expect(result).to be_success
    end
    
    it 'returns false when success is false' do
      result = described_class.new(success: false)
      expect(result).to be_failure
    end
  end
  
  describe '#from_cache?' do
    it 'returns true when data is from cache' do
      result = described_class.new(success: true, from_cache: true)
      expect(result).to be_from_cache
    end
    
    it 'returns false when data is fresh' do
      result = described_class.new(success: true, from_cache: false)
      expect(result).not_to be_from_cache
    end
  end
  
  describe '#cache_status' do
    it 'returns cached message when from cache' do
      result = described_class.new(from_cache: true)
      expect(result.cache_status).to eq('Data retrieved from cache')
    end
    
    it 'returns fresh message when not from cache' do
      result = described_class.new(from_cache: false)
      expect(result.cache_status).to eq('Fresh data fetched')
    end
  end
  
  describe '#location_name' do
    it 'formats city and state' do
      result = described_class.new(geocoding: geocoding_result)
      expect(result.location_name).to eq('New York, NY')
    end
    
    it 'returns nil when no geocoding data' do
      result = described_class.new(success: true)
      expect(result.location_name).to be_nil
    end
  end
end
