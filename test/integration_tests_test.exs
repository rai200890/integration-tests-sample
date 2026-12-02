defmodule IntegrationTestsTest do
  use ExUnit.Case, async: true

  doctest IntegrationTests

  describe "given root module" do
    test "when hello, then it returns world" do
      assert :world = IntegrationTests.hello()
    end
  end
end
