import Config

config :integration_tests,
  ecto_repos: [IntegrationTests.Repo],
  wiremock_url: "http://localhost:8089",
  app_url: "http://localhost:8088",
  database_cleaner_preserved_tables: ["schema_migrations"]

import_config "#{config_env()}.exs"
