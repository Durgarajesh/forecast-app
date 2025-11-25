# frozen_string_literal: true

require 'rails_helper'

##
# = GeocodingService Spec
#
# Comprehensive unit tests for the GeocodingService
#
# == Test Coverage
# - Successful geocoding
# - Invalid address handling
# - API error handling
# - Network error scenarios
# - Edge cases (blank input, malformed responses)
#
# == Testing Strategy
# - Uses WebMock to stub external API calls
# - Tests both success and failure paths
# - Validates result object structure
# - Ensures proper error messaging
#
RSpec.describe GeocodingService, type: :service do
  let(:service) { described_class.new(api_key: 'test_api_key') }
  let(:valid_address) { '1600 Pennsylvania Avenue NW, Washington, DC' }
  let(:base_url) { 'https://api.opencagedata.com/geocode/v1/json' }
  
  describe '#geocode' do
    context 'with valid address' do
      let(:successful_response) do
        {
          'results' => [
            {
              'geometry' => {
                'lat' => 38.8977,
                'lng' => -77.0365
              },
              'components' => {
                'postcode' => '20500',
                'city' => 'Washington',
                'state' => 'District of Columbia',
                'country' => 'United States'
              },
              'formatted' => '1600 Pennsylvania Avenue NW, Washington, DC 20500, USA'
            }
          ]
        }
      end
      
      before do
        stub_request(:get, base_url)
          .with(query: hash_including(q: valid_address))
          .to_return(
            status: 200,
            body: successful_response.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
      end
      
      it 'returns a successful result' do
        result = service.geocode(valid_address)
        
        expect(result).to be_success
        expect(result).not_to be_failure
      end
      
      it 'extracts latitude correctly' do
        result = service.geocode(valid_address)
        
        expect(result.latitude).to eq(38.8977)
      end
      
      it 'extracts longitude correctly' do
        result = service.geocode(valid_address)
        
        expect(result.longitude).to eq(-77.0365)
      end
      
      it 'extracts zip code correctly' do
        result = service.geocode(valid_address)
        
        expect(result.zip_code).to eq('20500')
      end
      
      it 'extracts formatted address' do
        result = service.geocode(valid_address)
        
        expect(result.formatted_address).to include('1600 Pennsylvania Avenue')
      end
      
      it 'extracts city, state, and country' do
        result = service.geocode(valid_address)
        
        expect(result.city).to eq('Washington')
        expect(result.state).to eq('District of Columbia')
        expect(result.country).to eq('United States')
      end
      
      it 'returns coordinates as hash' do
        result = service.geocode(valid_address)
        coords = result.coordinates
        
        expect(coords[:latitude]).to eq(38.8977)
        expect(coords[:longitude]).to eq(-77.0365)
      end
    end
    
    context 'with blank address' do
      it 'returns error result for empty string' do
        result = service.geocode('')
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address cannot be blank')
      end
      
      it 'returns error result for nil' do
        result = service.geocode(nil)
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address cannot be blank')
      end
    end
    
    context 'when address is not found' do
      before do
        stub_request(:get, base_url)
          .with(query: hash_including(q: 'InvalidAddress123XYZ'))
          .to_return(
            status: 200,
            body: { 'results' => [] }.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
      end
      
      it 'returns error result' do
        result = service.geocode('InvalidAddress123XYZ')
        
        expect(result).to be_failure
        expect(result.error_message).to eq('Address not found')
      end
    end
    
    context 'when API returns error status' do
      before do
        stub_request(:get, base_url)
          .with(query: hash_including(q: valid_address))
          .to_return(status: 401, body: 'Unauthorized')
      end
      
      it 'returns error result with API error message' do
        result = service.geocode(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to include('API error')
      end
    end
    
    context 'when network error occurs' do
      before do
        stub_request(:get, base_url)
          .with(query: hash_including(q: valid_address))
          .to_raise(SocketError.new('Network unreachable'))
      end
      
      it 'handles network errors gracefully' do
        result = service.geocode(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to include('Network error')
      end
    end
    
    context 'when timeout occurs' do
      before do
        stub_request(:get, base_url)
          .with(query: hash_including(q: valid_address))
          .to_timeout
      end
      
      it 'handles timeout errors gracefully' do
        result = service.geocode(valid_address)
        
        expect(result).to be_failure
        expect(result.error_message).to include('Network error')
      end
    end
    
    context 'with missing zip code in response' do
      let(:response_without_zip) do
        {
          'results' => [
            {
              'geometry' => { 'lat' => 40.0, 'lng' => -70.0 },
              'components' => { 'city' => 'Test City' },
              'formatted' => 'Test Address'
            }
          ]
        }
      end
      
      before do
        stub_request(:get, base_url)
          .to_return(
            status: 200,
            body: response_without_zip.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )
      end
      
      it 'handles missing zip code with default value' do
        result = service.geocode('address')
        
        expect(result).to be_success
        expect(result.zip_code).to eq('UNKNOWN')
      end
    end
  end
end

##
# = GeocodingResult Spec
#
# Unit tests for GeocodingResult value object
#
RSpec.describe GeocodingResult do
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
  
  describe '#coordinates' do
    it 'returns latitude and longitude as hash' do
      result = described_class.new(latitude: 40.7128, longitude: -74.0060)
      
      expect(result.coordinates).to eq({
        latitude: 40.7128,
        longitude: -74.0060
      })
    end
  end
end
