# frozen_string_literal: true

module ApplicationHelper
  ##
  # Format temperature with proper units
  #
  # @param temp [Float] Temperature value
  # @param units [String] Temperature units (°F, °C, K)
  # @return [String] Formatted temperature string
  #
  def format_temperature(temp, units = '°F')
    return 'N/A' if temp.nil?
    
    "#{temp}#{units}"
  end
  
  ##
  # Format cache status with icon
  #
  # @param from_cache [Boolean] Whether data is from cache
  # @return [String] Formatted cache status
  #
  def cache_status_icon(from_cache)
    from_cache ? '📦 Cached' : '🔄 Fresh'
  end
  
  ##
  # Display flash messages with proper styling
  #
  # @return [String] HTML for flash messages
  #
  def display_flash_messages
    flash.map do |type, message|
      content_tag(:div, message, class: "flash #{type}")
    end.join.html_safe
  end
end
