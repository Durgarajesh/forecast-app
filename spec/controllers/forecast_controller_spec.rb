# frozen_string_literal: true

require 'rails_helper'

##
# = ForecastController Spec
#
# Comprehensive controller tests for ForecastController
#
# == Test Coverage
# - GET index action
# - POST search action with valid address
# - POST search with blank address
# - Error handling from services
# - Flash messages
# - View rendering
#
# == Testing Strategy
# - Tests controller actions and responses
# - Mocks ForecastOrchestrator service
# - Validates HTTP responses and redirects
# - Tests error scenarios
#
RSpec.describe ForecastController, type: :controller do
  let(:orchestrator) { instance_double(ForecastOrchestrator) }
  
  before do
    allow(controller).to receive(:forecast_orchestrator).and_return(orchestrator)
  end
  
  describe 'GET #index' do
    it 'returns http success' do
      get :index
      
      expect(response).to have_http_status(:success)
    end
    
    it 'renders the index template' do
      get :index
      
      expect(response).to render_template(:index)
    end
  end
  
  describe 'POST #search' do
    let(:valid_address) { '123 Main St, New York, NY' }
    let(:geocoding_result) do
      GeocodingResult.new(
        success: true,
        latitude: 40.7589,
        longitude: -73.9851,
        zip_code: '10001',
        formatted_address: valid_address,
        city: 'New York',
        state: 'NY',
        country: 'United States'
      )
    end
    
    let(:weather_result) do
      WeatherResult.new(
        success: true,
        current_temperature: 72.5,
        high_temperature: 78.0,
        low_temperature: 65.0,
        conditions: 'Clear sky',
        units: '°F',
        timestamp: Time.current
      )
    end
    
    let(:successful_forecast) do
      ForecastResult.new(
        success: true,
        geocoding: geocoding_result,
        weather: weather_result,
        from_cache: false
      )
    end
    
    context 'with valid address' do
      before do
        allow(orchestrator).to receive(:get_forecast)
          .with(valid_address)
          .and_return(successful_forecast)
      end
      
      it 'returns http success' do
        post :search, params: { address: valid_address }
        
        expect(response).to have_http_status(:success)
      end
      
      it 'renders the show template' do
        post :search, params: { address: valid_address }
        
        expect(response).to render_template(:show)
      end
      
      it 'assigns @result with forecast data' do
        post :search, params: { address: valid_address }
        
        expect(assigns(:result)).to eq(successful_forecast)
        expect(assigns(:result)).to be_success
      end
      
      it 'calls orchestrator with address' do
        expect(orchestrator).to receive(:get_forecast).with(valid_address)
        
        post :search, params: { address: valid_address }
      end
    end
    
    context 'with blank address' do
      it 'renders index template' do
        post :search, params: { address: '' }
        
        expect(response).to render_template(:index)
      end
      
      it 'sets error flash message' do
        post :search, params: { address: '' }
        
        expect(flash.now[:error]).to eq('Please enter an address')
      end
      
      it 'does not call orchestrator' do
        expect(orchestrator).not_to receive(:get_forecast)
        
        post :search, params: { address: '' }
      end
    end
    
    context 'when forecast fails' do
      let(:failed_forecast) do
        ForecastResult.new(
          success: false,
          error_message: 'Address not found'
        )
      end
      
      before do
        allow(orchestrator).to receive(:get_forecast)
          .with(valid_address)
          .and_return(failed_forecast)
      end
      
      it 'renders index template' do
        post :search, params: { address: valid_address }
        
        expect(response).to render_template(:index)
      end
      
      it 'sets error flash message' do
        post :search, params: { address: valid_address }
        
        expect(flash.now[:error]).to eq('Address not found')
      end
    end
    
    context 'when unexpected error occurs' do
      before do
        allow(orchestrator).to receive(:get_forecast)
          .and_raise(StandardError.new('Unexpected error'))
      end
      
      it 'handles error gracefully' do
        post :search, params: { address: valid_address }
        
        expect(response).to render_template(:index)
      end
      
      it 'sets generic error message' do
        post :search, params: { address: valid_address }
        
        expect(flash.now[:error]).to include('unexpected error')
      end
    end
    
    context 'with cached result' do
      let(:cached_forecast) do
        ForecastResult.new(
          success: true,
          geocoding: geocoding_result,
          weather: weather_result,
          from_cache: true
        )
      end
      
      before do
        allow(orchestrator).to receive(:get_forecast)
          .with(valid_address)
          .and_return(cached_forecast)
      end
      
      it 'assigns result with cache indicator' do
        post :search, params: { address: valid_address }
        
        expect(assigns(:result)).to be_from_cache
      end
    end
  end
end
