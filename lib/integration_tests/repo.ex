defmodule IntegrationTests.Repo do
  use Ecto.Repo,
    otp_app: :integration_tests,
    adapter: Ecto.Adapters.Postgres
end
