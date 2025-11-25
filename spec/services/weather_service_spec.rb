# frozen_string_literal: true

require 'rails_helper'

##
# = WeatherService Spec
#
# Comprehensive unit tests for the WeatherService
#
# == Test Coverage
# - Successful weather data retrieval
# - Current temperature extraction
# - High/low temperature calculation
# - API error handling
# - Invalid coordinates validation
# - Network error scenarios
# - Temperature unit handling
#
# == Testing Strategy
# - Uses WebMock to stub OpenWeatherMap API
# - Tests coordinate validation
# - Validates result object structure
# - Tests multiple temperature units
#
RSpec.describe WeatherService, type: :service do
  let(:service) { described_class.new(api_key: 'test_api_key') }
  let(:valid_latitude) { 40.7128 }
  let(:valid_longitude) { -74.0060 }
  let(:current_weather_url) { 'https://api.openweathermap.org/data/2.5/weather' }
  let(:forecast_url) { 'https://api.openweathermap.org/data/2.5/forecast' }
  
  describe '#fetch_forecast' do
    context 'with valid coordinates' do
      let(:current_weather_response) do
        {
          'main' => {
            'temp' => 72.5,
            'feels_like' => 70.3,
            'humidity' => 65
          },
          'weather' => [
            {
              'description' => 'clear sky',
              'icon' => '01d'
            }
          ],
          'wind' => {
            'speed' => 5.82
          }
        }
      end
      
      let(:forecast_response) do
        {
          'list' => [
            { 'main' => { 'temp' => 75.0 } },
            { 'main' => { 'temp' => 78.0 } },
            { 'main' => { 'temp' => 73.0 } },
            { 'main' => { 'temp' => 70.0 } },
            { 'main' => { 'temp' => 68.0 } },
            { 'main' => { 'temp' => 72.0 } },
            { 'main' => { 'temp' => 76.0 } },
            { 'main' => { 'temp' => 74.0 } }
          ]
        }
      end
      
      before do
        stub_request(:get, current_weather_url)
          .with(query: hash_including(lat: valid_latitude, lon: valid_longitude))
          .to_return(
            status: 200,
            body: current_weather_response.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
        
        stub_request(:get, forecast_url)
          .with(query: hash_including(lat: valid_latitude, lon: valid_longitude))
          .to_return(
            status: 200,
            body: forecast_response.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
      end
      
      it 'returns a successful result' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result).to be_success
        expect(result).not_to be_failure
      end
      
      it 'extracts current temperature correctly' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.current_temperature).to eq(72.5)
      end
      
      it 'extracts feels like temperature' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.feels_like_temperature).to eq(70.3)
      end
      
      it 'extracts weather conditions' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.conditions).to eq('Clear sky')
      end
      
      it 'extracts humidity' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.humidity).to eq(65)
      end
      
      it 'extracts wind speed' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.wind_speed).to eq(5.8)
      end
      
      it 'extracts icon code' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.icon_code).to eq('01d')
      end
      
      it 'calculates high temperature from forecast' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.high_temperature).to eq(78.0)
      end
      
      it 'calculates low temperature from forecast' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.low_temperature).to eq(68.0)
      end
      
      it 'sets correct temperature units (Fahrenheit by default)' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.units).to eq('°F')
      end
      
      it 'includes timestamp' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.timestamp).to be_present
        expect(result.timestamp).to be_a(Time)
      end
      
      it 'formats temperature range correctly' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.temperature_range).to eq('High: 78.0°F, Low: 68.0°F')
      end
      
      it 'converts result to hash' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        hash = result.to_h
        
        expect(hash).to be_a(Hash)
        expect(hash[:success]).to be true
        expect(hash[:current_temperature]).to eq(72.5)
      end
    end
    
    context 'with invalid coordinates' do
      it 'returns error for nil latitude' do
        result = service.fetch_forecast(latitude: nil, longitude: valid_longitude)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Invalid coordinates')
      end
      
      it 'returns error for nil longitude' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: nil)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Invalid coordinates')
      end
      
      it 'returns error for out-of-range latitude' do
        result = service.fetch_forecast(latitude: 91.0, longitude: valid_longitude)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Invalid coordinates')
      end
      
      it 'returns error for out-of-range longitude' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: 181.0)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Invalid coordinates')
      end
    end
    
    context 'when API returns error' do
      before do
        stub_request(:get, current_weather_url)
          .to_return(
            status: 401,
            body: { 'message' => 'Invalid API key' }.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
      end
      
      it 'handles API errors gracefully' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result).to be_failure
        expect(result.error_message).to be_present
      end
    end
    
    context 'when network error occurs' do
      before do
        stub_request(:get, current_weather_url)
          .to_raise(SocketError.new('Network unreachable'))
      end
      
      it 'handles network errors gracefully' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result).to be_failure
        expect(result.error_message).to include('Network error')
      end
    end
    
    context 'when timeout occurs' do
      before do
        stub_request(:get, current_weather_url)
          .to_timeout
      end
      
      it 'handles timeout errors gracefully' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result).to be_failure
        expect(result.error_message).to include('Network error')
      end
    end
    
    context 'with metric units' do
      let(:service) { described_class.new(api_key: 'test_api_key', units: 'metric') }
      let(:response) do
        {
          'main' => { 'temp' => 22.5, 'feels_like' => 21.0, 'humidity' => 60 },
          'weather' => [{ 'description' => 'sunny', 'icon' => '01d' }],
          'wind' => { 'speed' => 3.5 }
        }
      end
      
      before do
        stub_request(:get, current_weather_url).to_return(
          status: 200,
          body: response.to_json,
          headers: { 'Content-Type' => 'application/json' }
        )
        
        stub_request(:get, forecast_url).to_return(
          status: 200,
          body: { 'list' => [{ 'main' => { 'temp' => 25.0 } }] }.to_json,
          headers: { 'Content-Type' => 'application/json' }
        )
      end
      
      it 'uses Celsius units' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result.units).to eq('°C')
      end
    end
    
    context 'with missing forecast data' do
      before do
        stub_request(:get, current_weather_url).to_return(
          status: 200,
          body: {
            'main' => { 'temp' => 72.0 },
            'weather' => [{ 'description' => 'clear' }]
          }.to_json
        )
        
        stub_request(:get, forecast_url).to_return(
          status: 200,
          body: { 'list' => [] }.to_json
        )
      end
      
      it 'handles missing forecast data gracefully' do
        result = service.fetch_forecast(latitude: valid_latitude, longitude: valid_longitude)
        
        expect(result).to be_success
        expect(result.high_temperature).to be_nil
        expect(result.low_temperature).to be_nil
      end
    end
  end
end

##
# = WeatherResult Spec
#
# Unit tests for WeatherResult value object
#
RSpec.describe WeatherResult do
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
  
  describe '#temperature_range' do
    it 'formats temperature range correctly' do
      result = described_class.new(
        high_temperature: 85.0,
        low_temperature: 65.0,
        units: '°F'
      )
      
      expect(result.temperature_range).to eq('High: 85.0°F, Low: 65.0°F')
    end
    
    it 'returns nil when temperatures are missing' do
      result = described_class.new(units: '°F')
      
      expect(result.temperature_range).to be_nil
    end
  end
end
