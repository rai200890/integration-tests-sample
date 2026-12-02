import Config

config :integration_tests, IntegrationTests.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  port: String.to_integer(System.get_env("POSTGRES_PORT", "5433")),
  database: "integration_tests_dev",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 5
