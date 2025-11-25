# frozen_string_literal: true

##
# = ForecastController
#
# Controller responsible for handling weather forecast requests and rendering results
#
# == Responsibility
# - Handle user input (address search)
# - Coordinate with ForecastOrchestrator service
# - Render forecast results or error messages
# - Provide RESTful interface for forecast operations
#
# == Actions
# - index: Display search form
# - search: Process address and display forecast results
#
# == Design Pattern
# MVC Pattern - Controller layer handling HTTP requests/responses
# Thin Controller Pattern - Business logic delegated to services
#
class ForecastController < ApplicationController
  ##
  # Display the main search form
  #
  # GET /
  # GET /forecast
  #
  def index
    # Render search form (app/views/forecast/index.html.erb)
  end
  
  ##
  # Process address search and display forecast results
  #
  # POST /forecast/search
  #
  # @param address [String] The address to search (from params)
  #
  def search
    # Extract address from parameters
    address = params[:address]
    
    # Validate input presence
    if address.blank?
      flash.now[:error] = 'Please enter an address'
      render :index
      return
    end
    
    # Fetch forecast using orchestrator service
    @result = forecast_orchestrator.get_forecast(address)
    
    if @result.success?
      # Success - render results
      render :show
    else
      # Error - display error message and return to search form
      flash.now[:error] = @result.error_message
      render :index
    end
  rescue StandardError => e
    # Catch unexpected errors and log them
    Rails.logger.error("Controller error: #{e.message}\n#{e.backtrace.join("\n")}")
    flash.now[:error] = 'An unexpected error occurred. Please try again.'
    render :index
  end
  
  private
  
  ##
  # Get instance of forecast orchestrator
  # Uses dependency injection for testability
  #
  # @return [ForecastOrchestrator] Orchestrator instance
  #
  def forecast_orchestrator
    @forecast_orchestrator ||= ForecastOrchestrator.new
  end
end
