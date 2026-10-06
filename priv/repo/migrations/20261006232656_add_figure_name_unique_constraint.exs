defmodule SbgInv.Repo.Migrations.AddFigureNameUniqueConstraint do
  use Ecto.Migration

  def change do
    create unique_index(:figures, [:name])
  end
end
