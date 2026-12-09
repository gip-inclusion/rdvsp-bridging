require "rails_helper"

RSpec.describe "The database pool" do
  it "has a connection for each Puma and GoodJob thread, GoodJob's listener and its cron" do
    puma_threads = ENV.fetch("RAILS_MAX_THREADS", 5).to_i

    expect(ActiveRecord::Base.connection_pool.size).to be >= puma_threads + GoodJob.configuration.max_threads + 2
  end
end
