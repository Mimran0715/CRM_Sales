
import pandas as pd
from pathlib import Path

# 1. Load datasets
DATA_DIR = Path("data")

accounts = pd.read_csv(DATA_DIR / "accounts.csv")
dictionary = pd.read_csv(DATA_DIR / "data_dictionary.csv")
products = pd.read_csv(DATA_DIR / "products.csv")
pipeline = pd.read_csv(DATA_DIR / "sales_pipeline.csv")
teams = pd.read_csv(DATA_DIR / "sales_teams.csv")

datasets = {
    "accounts": accounts,
    "data_dictionary": dictionary,
    "products": products,
    "sales_pipeline": pipeline,
    "sales_teams": teams
}


# 2. Print unique values for each column
def print_unique_values(df):

    for col in df.columns:
        print(f"\n{col}:")
        print("Unique count:", df[col].nunique(dropna=False))
        print(df[col].unique())


# 3. General data quality assessment
def assess_data(df, name):

    print(f"\n{'='*50}")
    print(f"DATASET: {name}")
    print(f"{'='*50}")

    # Structure
    print("\n--- Structure ---")
    print("Shape:", df.shape)
    print("\nData types:")
    print(df.dtypes)

    # Missing values
    print("\n--- Missing Values ---")
    missing = pd.DataFrame({
        "Missing Count": df.isnull().sum(),
        "Missing %": (df.isnull().mean() * 100).round(2)
    })
    print(missing[missing["Missing Count"] > 0])

    # Duplicates
    print("\n--- Duplicates ---")
    print("Duplicate rows:", df.duplicated().sum())

    # Numerical statistics
    print("\n--- Numerical Statistics ---")
    print(df.describe())

    # Categorical columns
    print("\n--- Categorical Columns ---")
    for col in df.select_dtypes(include="object,str").columns:
        print(f"\n{col}:")
        print("Unique values:", df[col].nunique())
        print("Whitespace issues:",
              df[col].str.strip().ne(df[col]).sum())

    # Unique values across all columns
    print("\n--- Unique Values ---")
    print_unique_values(df)


# 4. Run assessment on all datasets
for name, df in datasets.items():
    assess_data(df, name)


# 5. Date validation
print("\n--- Date Validation ---")

for col in ["engage_date", "close_date"]:
    parsed = pd.to_datetime(pipeline[col], errors="coerce")
    invalid = pipeline[col].notna() & parsed.isna()

    print(f"{col} invalid dates:", invalid.sum())

engage = pd.to_datetime(pipeline["engage_date"], errors="coerce")
close = pd.to_datetime(pipeline["close_date"], errors="coerce")

print("Close before engagement:", (close < engage).sum())


# 6. Potential numerical outliers (IQR)
print("\n--- Potential Outliers (IQR) ---")

for name, df in datasets.items():
    for col in df.select_dtypes(include="number").columns:

        q1 = df[col].quantile(0.25)
        q3 = df[col].quantile(0.75)
        iqr = q3 - q1

        lower = q1 - 1.5 * iqr
        upper = q3 + 1.5 * iqr

        outliers = df[
            (df[col] < lower) | (df[col] > upper)
        ]

        print(f"{name}.{col}: {len(outliers)} potential outliers")


# 7. Referential integrity
print("\n--- Referential Integrity ---")

references = {
    "account": accounts["account"],
    "product": products["product"],
    "sales_agent": teams["sales_agent"]
}

for col, reference in references.items():

    missing = pipeline[col].isna().sum()

    unmatched = (
        pipeline[col].notna() &
        ~pipeline[col].isin(reference)
    ).sum()

    print(f"\n{col}:")
    print("Missing values:", missing)
    print("Unmatched values:", unmatched)


print("\nData quality assessment complete.")
