import os
import sys
import sqlite3
from urllib.parse import parse_qs, quote

import pandas as pd
import plotly.express as px
import dash_ag_grid as dag
from dash import Dash, dcc, html, Input, Output, ctx

DB = os.path.abspath(sys.argv[1])
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8050

HERE = os.path.dirname(os.path.abspath(__file__))

app = Dash(__name__, suppress_callback_exceptions=True)
app.title = "Variant Calling Dashboard"


def query(sql, params=()):
    # Open a new connection for each query to avoid thread errors.
    with sqlite3.connect(DB) as con:
        return pd.read_sql_query(sql, con, params=params)


def make_grid(grid_id, df):
    return dag.AgGrid(
        id=grid_id,
        rowData=df.to_dict("records"),
        columnDefs=[{"field": c} for c in df.columns],
        columnSize="sizeToFit",
        dashGridOptions={"pagination": True, "paginationPageSize": 20},
        style={"height": "350px"},
    )


def get_runs():
    path = os.path.join(HERE, "..", "db", "queries", "q1.sql")
    with open(path) as f:
        return query(f.read())


def runs_page():
    runs = get_runs()

    links = [
        html.Li(
            dcc.Link(
                str(run_id),
                href="/results?run=" + quote(str(run_id), safe="")
            )
        )
        for run_id in runs["run_id"]
    ]

    return html.Div([
        html.H1("Variant Calling Runs"),
        html.P("Select a run to view its results."),
        make_grid("runs-table", runs),
        html.H3("Run results"),
        html.Ul(links),
    ])


def get_sites(run_id):
    return query(
        """
        SELECT chrom, pos, ref, alt, qual, filter
        FROM variants
        WHERE run_id = ?
        ORDER BY variant_id
        """,
        (run_id,),
    )


def get_samples(run_id):
    return query(
        """
        SELECT rs.sample_id,
               rs.condition,
               s.phenotype,
               s.is_synthetic_phenotype
        FROM run_samples AS rs
        LEFT JOIN samples AS s
          ON rs.sample_id = s.sample_id
        WHERE rs.run_id = ?
        ORDER BY rs.sample_id
        """,
        (run_id,),
    )


def add_site_type(df):
    df = df.copy()

    def classify(row):
        ref = str(row["ref"])
        alt = str(row["alt"])

        if "," in alt:
            return "multiallelic"
        if len(ref) == 1 and len(alt) == 1:
            return "SNP"
        return "indel"

    df["site_type"] = df.apply(classify, axis=1)
    return df


def results_page(run_id):
    known_runs = set(get_runs()["run_id"].astype(str))

    if run_id not in known_runs:
        return html.Div([
            dcc.Link("Back to runs", href="/"),
            html.H2("Run not found"),
        ])

    sites = add_site_type(get_sites(run_id))
    samples = get_samples(run_id)

    filter_counts = (
        sites.groupby("filter", dropna=False)
        .size()
        .reset_index(name="count")
    )

    type_counts = (
        sites.groupby("site_type")
        .size()
        .reset_index(name="count")
    )

    filter_fig = px.bar(
        filter_counts,
        x="filter",
        y="count",
        title="How many sites passed, and why did others fail?",
        labels={"filter": "Filter", "count": "Number of sites"},
    )

    type_fig = px.bar(
        type_counts,
        x="site_type",
        y="count",
        title="How many SNPs, indels and multiallelic sites?",
        labels={"site_type": "Site type", "count": "Number of sites"},
    )

    qual_fig = px.histogram(
        sites,
        x="qual",
        title="How confident are the variant calls?",
        labels={"qual": "Quality score"},
    )

    return html.Div([
        dcc.Link("Back to runs", href="/"),
        html.H1("Results: " + run_id),

        html.H2("Variant plots"),
        dcc.Graph(id="plot-filter", figure=filter_fig),
        dcc.Graph(id="plot-type", figure=type_fig),
        dcc.Graph(id="plot-qual", figure=qual_fig),

        html.H2("Samples"),
        html.P(
            "Phenotype values are synthetic and are not "
            "real clinical observations."
        ),
        make_grid("samples-table", samples),

        html.H2("Variant sites"),
        html.P("Click a bar in the filter or site-type plot to filter sites."),
        make_grid("sites-table", sites[
            ["chrom", "pos", "ref", "alt", "qual", "filter"]
        ]),
    ])


app.layout = html.Div([
    dcc.Location(id="url", refresh=False),
    html.Div(id="page-content"),
], style={
    "maxWidth": "1100px",
    "margin": "auto",
    "padding": "24px",
    "fontFamily": "Arial, sans-serif",
})


@app.callback(
    Output("page-content", "children"),
    Input("url", "pathname"),
    Input("url", "search"),
)
def display_page(pathname, search):
    if pathname == "/results":
        run_id = parse_qs((search or "").lstrip("?")).get("run", [""])[0]
        return results_page(run_id)

    return runs_page()


@app.callback(
    Output("sites-table", "rowData"),
    Input("plot-filter", "clickData"),
    Input("plot-type", "clickData"),
    Input("url", "search"),
)
def filter_sites(filter_click, type_click, search):
    run_id = parse_qs((search or "").lstrip("?")).get("run", [""])[0]

    sites = add_site_type(get_sites(run_id))

    if ctx.triggered_id == "plot-filter" and filter_click:
        point = filter_click["points"][0]
        category = point.get("label", point.get("x"))
        sites = sites[sites["filter"] == category]

    elif ctx.triggered_id == "plot-type" and type_click:
        point = type_click["points"][0]
        category = point.get("label", point.get("x"))
        sites = sites[
            sites["site_type"].str.lower() == str(category).lower()
        ]

    return sites[
        ["chrom", "pos", "ref", "alt", "qual", "filter"]
    ].to_dict("records")


if __name__ == "__main__":
    app.run(port=PORT, debug=False)
