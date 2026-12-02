defmodule IntegrationTests.DatabaseCleanerTest do
  @moduledoc """
  IntegrationCase + `DatabaseCleaner` truncate wipe.

  ## Scenario 1 — truncate posts (success)

  Inserted rows are removed after `clean_database/2`.
  """

  use IntegrationTests.IntegrationCase, async: false

  @moduletag :db

  alias IntegrationTests.DatabaseCleaner
  alias IntegrationTests.Post
  alias IntegrationTests.Repo

  @attrs %{title: "to-wipe"}

  describe "given rows exist (successful scenarios)" do
    test "when clean_database truncate, then posts table is empty" do
      assert {:ok, _} =
               %Post{}
               |> Post.changeset(%{title: @attrs.title})
               |> Repo.insert()

      assert [_ | _] = Repo.all(Post)

      assert :ok = DatabaseCleaner.clean_database(Repo, :truncate)
      assert [] = Repo.all(Post)
    end
  end
end
