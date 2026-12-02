import Config

config :integration_tests,
  wiremock_url: System.get_env("WIREMOCK_URL", "http://localhost:8089"),
  app_url: System.get_env("APP_URL", "http://localhost:8088")

config :integration_tests, IntegrationTests.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: String.to_integer(System.get_env("POSTGRES_PORT", "5433")),
  database: "integration_tests_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

config :logger, level: :warning
