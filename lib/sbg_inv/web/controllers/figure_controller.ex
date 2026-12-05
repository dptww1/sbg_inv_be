defmodule SbgInv.Web.FigureController do

  use SbgInv.Web, :controller

  import SbgInv.Web.ControllerMacros

  alias Ecto.Changeset
  alias SbgInv.Web.{ArmyList, Authentication, Character, Figure}

  def create(conn, %{"figure" => params}) do
    with_admin_user conn do
      create_similar_or_upsert(conn, params, Map.get(params, "same_as"))
    end
  end

  def update(conn, %{"id" => id, "figure" => params}) do
    with_admin_user conn do
      figure =
        Figure.query_by_id(id)
        |> Figure.with_factions
        |> Figure.with_characters_and_resources_and_rules
        |> Repo.one!

      update_or_create(conn, figure, params)
    end
  end

  def show(conn, %{"id" => id}) do
    figure = load_figure(conn, id)
    _show(conn, figure)
  end

  defp _show(conn, nil) do
    send_resp(conn, :not_found, err_msg_obj("Bad figure ID!!!!"))
  end
  defp _show(conn, figure) do
    stats = figure.id
    |> Figure.query_stats
    |> Repo.one
    render(conn, "figure.json", %{figure: figure, figure_stats: stats})
  end

  defp create_similar_or_upsert(conn, params, nil), do: update_or_create(conn, %Figure{}, params)
  defp create_similar_or_upsert(conn, params, ""), do: update_or_create(conn, %Figure{}, params)
  defp create_similar_or_upsert(conn, params, same_as) do
    src_figure = Figure.query_by_id(same_as)
                 |> Figure.with_factions
                 |> Figure.with_scenarios
                 |> Figure.with_characters_and_resources_and_rules()
                 |> Repo.one
    create_similar_figure(conn, src_figure, params)
  end

  defp update_or_create(conn, figure, params) do
    ffs = Map.get(params, "factions", [])
    |> Enum.map(&ArmyList.query_by_abbrev/1)
    |> Enum.map(&Repo.one/1)
    |> Enum.map(&(%{:faction_id => &1.id}))
    |> Enum.into([])

    chs = Map.get(params, "character_ids", [])
    |> Enum.map(&Character.query_by_id/1)
    |> Enum.map(&Repo.one/1)

    changeset =
      Figure.changeset_with_characters(
        figure,
        params
        |> Map.put("faction_figure", ffs)
        |> Map.put("characters", chs))

    case Repo.insert_or_update(changeset) do
      {:ok, figure} ->
        figure = load_figure(conn, figure.id)
        if Map.get(params, "create_char"), do: create_character(figure)
        render(conn, "figure.json", figure: figure)

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> put_view(SbgInv.Web.ChangesetView)
        |> render("error.json", changeset: changeset)
    end
  end

  defp create_similar_figure(conn, nil, _) do
    send_resp(conn, :not_found, err_msg_obj("Bad similar figure ID!"))
  end
  defp create_similar_figure(conn, src_figure, params) do
    ffs = Enum.map(src_figure.faction_figure, &(%{faction_id: &1.faction_id}))

    new_figure = %Figure{
      name: Map.get(params, "name"),
      plural_name: Map.get(params, "plural_name"),
      type: src_figure.type,
      unique: src_figure.unique,
      slug: Map.get(params, "slug")
    }

    changeset = Figure.changeset(new_figure, %{"faction_figure" => ffs})
                |> Changeset.put_assoc(:role, src_figure.role)
    |> Changeset.put_assoc(:characters, src_figure.characters)

    case Repo.insert_or_update(changeset) do
      {:ok, figure}        -> render(conn, "figure.json", figure: load_figure(conn, figure.id))
      {:error, _changeset} -> send_resp(conn, :unprocessable_entity, "")
    end
  end

  defp create_character(figure) do
    changeset = Character.changeset(%Character{}, %{
      "name" => figure.name,
      "figure_ids" => [ figure.id ]
    })

    Repo.insert(changeset)
  end

  defp load_figure(conn, id) do
    user_id = Authentication.user_id(conn)

    Figure.query_by_id(id)
    |> Figure.with_factions
    |> Figure.with_scenarios
    |> Figure.with_user(user_id)
    |> Figure.with_user_history(user_id)
    |> Figure.with_characters_and_resources_and_rules()
    |> Repo.one
  end
end
