# Add your own tasks in files placed in lib/tasks ending in .rake,
# for example lib/tasks/capistrano.rake, and they will automatically be available to Rake.

require_relative "config/application"

Rails.application.load_tasks

# Custom rake tasks for the Weather Forecast Application

namespace :cache do
  desc "Clear all weather forecast caches"
  task :clear => :environment do
    puts "Clearing all weather forecast caches..."
    Rails.cache.delete_matched("weather_forecast:*")
    puts "✅ Cache cleared successfully!"
  end
  
  desc "Display cache statistics"
  task :stats => :environment do
    puts "Cache Statistics"
    puts "=" * 50
    
    # This is a simple example - production would use Redis INFO
    keys = Rails.cache.redis.keys("weather_forecast:*")
    puts "Total cached forecasts: #{keys.length}"
    
    if keys.any?
      puts "\nCached ZIP codes:"
      keys.each do |key|
        zip = key.split(':').last
        ttl = Rails.cache.redis.ttl(key)
        puts "  #{zip} (expires in #{ttl}s)"
      end
    end
  end
end

namespace :test do
  desc "Run tests with coverage report"
  task :coverage => :environment do
    ENV['COVERAGE'] = 'true'
    Rake::Task['spec'].invoke
    puts "\n📊 Coverage report generated in coverage/index.html"
  end
end

namespace :app do
  desc "Display application information"
  task :info => :environment do
    puts "Weather Forecast Application"
    puts "=" * 50
    puts "Ruby Version: #{RUBY_VERSION}"
    puts "Rails Version: #{Rails.version}"
    puts "Environment: #{Rails.env}"
    puts "Cache Store: #{Rails.cache.class}"
    puts "Redis URL: #{ENV.fetch('REDIS_URL', 'Not configured')}"
    puts "\nAPI Keys Configured:"
    puts "  OpenWeather: #{ENV['OPENWEATHER_API_KEY'].present? ? '✅' : '❌'}"
    puts "  Geocoding: #{ENV['GEOCODING_API_KEY'].present? ? '✅' : '❌'}"
  end
  
  desc "Check system dependencies"
  task :check => :environment do
    puts "Checking system dependencies..."
    puts "=" * 50
    
    # Check Redis
    begin
      Rails.cache.redis.ping
      puts "✅ Redis: Connected"
    rescue => e
      puts "❌ Redis: Not connected (#{e.message})"
    end
    
    # Check API keys
    if ENV['OPENWEATHER_API_KEY'].present?
      puts "✅ OpenWeather API Key: Configured"
    else
      puts "❌ OpenWeather API Key: Missing"
    end
    
    if ENV['GEOCODING_API_KEY'].present?
      puts "✅ Geocoding API Key: Configured"
    else
      puts "❌ Geocoding API Key: Missing"
    end
    
    puts "\n✅ System check complete!"
  end
end
