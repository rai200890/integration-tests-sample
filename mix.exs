defmodule IntegrationTests.MixProject do
  use Mix.Project

  def project do
    [
      app: :integration_tests,
      version: "0.1.0",
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases()
    ]
  end

  def cli do
    [
      preferred_envs: [
        "test.all": :test,
        "test.chaos": :test,
        "ecto.setup": :test,
        "ecto.reset": :test
      ]
    ]
  end

  def application do
    [
      mod: {IntegrationTests.Application, []},
      extra_applications: [:logger]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:req, "~> 0.5"},
      {:ecto_sql, "~> 3.12"},
      {:postgrex, ">= 0.0.0"}
    ]
  end

  defp aliases do
    [
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["test --exclude integration --exclude db --exclude toxiproxy"],
      "test.all": [
        "ecto.create --quiet",
        "ecto.migrate --quiet",
        "test --include integration --include db --exclude toxiproxy"
      ],
      "test.chaos": [
        "ecto.create --quiet",
        "ecto.migrate --quiet",
        "test --only toxiproxy"
      ]
    ]
  end
end
