import pandas as pd
import numpy as np
import seaborn as sns
import matplotlib.pyplot as plt
import scipy.stats as stats
import warnings
warnings.filterwarnings("ignore")

# ===================== LOAD DATA =====================
public_df = pd.read_csv("Public_Transport_Delay_Log.csv")
signal_df = pd.read_csv("Signal_Timing_Config.csv")
traffic_df = pd.read_csv("Traffic_Volume_Log.csv")

# ===================== INITIAL EDA =====================
print("\n--- PUBLIC TRANSPORT DATA ---")
print(public_df.info())
print("\nDescriptive Statistics (Public Transport):\n", public_df.describe(include='all'))
print("\nMissing Values (Public Transport):\n", public_df.isnull().sum())

print("\n--- SIGNAL DATA ---")
print(signal_df.info())
print("\nDescriptive Statistics (Signal):\n", signal_df.describe(include='all'))
print("\nMissing Values (Signal):\n", signal_df.isnull().sum())

print("\n--- TRAFFIC VOLUME DATA ---")
print(traffic_df.info())
print("\nDescriptive Statistics (Traffic Volume):\n", traffic_df.describe(include='all'))
print("\nMissing Values (Traffic Volume):\n", traffic_df.isnull().sum())

# ===================== DATE/TIME CONVERSIONS =====================
public_df['scheduled_arrival_ts'] = pd.to_datetime(public_df['scheduled_arrival_ts'], errors='coerce')
public_df['actual_arrival_ts'] = pd.to_datetime(public_df['actual_arrival_ts'], errors='coerce')
public_df['date'] = pd.to_datetime(public_df['date'], errors='coerce')

signal_df['effective_start_ts'] = pd.to_datetime(signal_df['effective_start_ts'], errors='coerce')
signal_df['effective_end_ts'] = pd.to_datetime(signal_df['effective_end_ts'], errors='coerce')

traffic_df['timestamp_utc'] = pd.to_datetime(traffic_df['timestamp_utc'], errors='coerce')
traffic_df['date'] = pd.to_datetime(traffic_df['date'], errors='coerce')

# ===================== FEATURE ENGINEERING =====================
# Public transport delay category
public_df['delay_category'] = pd.cut(public_df['delay_minutes'],
                                     bins=[-1, 0, 5, 15, 60, np.inf],
                                     labels=['On Time', 'Minor', 'Moderate', 'Severe', 'Extreme'])

# Signal duration in minutes
signal_df['duration_min'] = signal_df['duration_sec'] / 60

# ===================== UNIVARIATE VISUALIZATIONS =====================
# Delay Distribution
plt.figure(figsize=(12, 4))
plt.subplot(1, 3, 1)
public_df['delay_minutes'].hist(bins=20)
plt.title('Histogram - Delay Minutes')

plt.subplot(1, 3, 2)
sns.boxplot(x=public_df['delay_minutes'])
plt.title('Boxplot - Delay Minutes')

plt.subplot(1, 3, 3)
stats.probplot(public_df['delay_minutes'].dropna(), dist="norm", plot=plt)
plt.title('Q-Q Plot - Delay Minutes')
plt.tight_layout()
plt.show()

# Vehicle Count Over Time
plt.figure(figsize=(10, 4))
sns.lineplot(x='timestamp_utc', y='vehicle_count_total', hue='vehicle_type', data=traffic_df)
plt.title("Traffic Volume Over Time")
plt.xticks(rotation=45)
plt.tight_layout()
plt.show()

# ===================== DATA CLEANING =====================
# Remove duplicates
public_df.drop_duplicates(inplace=True)
signal_df.drop_duplicates(inplace=True)
traffic_df.drop_duplicates(inplace=True)

# Fill missing values
public_df['delay_minutes'].fillna(public_df['delay_minutes'].median(), inplace=True)
public_df['delay_reason'].fillna("Unknown", inplace=True)

signal_df['duration_sec'].fillna(signal_df['duration_sec'].median(), inplace=True)
traffic_df['vehicle_count_total'].fillna(traffic_df['vehicle_count_total'].median(), inplace=True)

# Outlier removal in delay_minutes using IQR
Q1 = public_df['delay_minutes'].quantile(0.25)
Q3 = public_df['delay_minutes'].quantile(0.75)
IQR = Q3 - Q1
public_df = public_df[(public_df['delay_minutes'] >= Q1 - 1.5 * IQR) & 
                      (public_df['delay_minutes'] <= Q3 + 1.5 * IQR)]

# ===================== SKEWNESS & KURTOSIS =====================
# ===================== SUMMARY STATS (Mean, Median, Mode, Skewness, Kurtosis) =====================
def summary_stats(df, name):
    print(f"\n===== {name} Dataset Summary =====\n")
    for col in df.select_dtypes(include=[np.number]).columns:
        mean_val = df[col].mean()
        median_val = df[col].median()
        mode_val = df[col].mode()[0] if not df[col].mode().empty else None
        skew_val = df[col].skew()
        kurt_val = df[col].kurtosis()
        
        print(f"{col}:")
        print(f"   Mean     = {mean_val:.2f}")
        print(f"   Median   = {median_val:.2f}")
        print(f"   Mode     = {mode_val:.2f}")
        print(f"   Skewness = {skew_val:.2f}")
        print(f"   Kurtosis = {kurt_val:.2f}\n")

# Call function for all datasets
summary_stats(public_df, "Public Transport")
summary_stats(signal_df, "Signal")
summary_stats(traffic_df, "Traffic Volume")
# ===================== FIX HIGH SKEWNESS =====================
print("\n--- Skewness Correction for Traffic Volume ---")
print("Original Skewness:", traffic_df['vehicle_count_total'].skew())

# Apply log transformation (handles skewness well)
traffic_df['vehicle_count_total_log'] = np.log1p(traffic_df['vehicle_count_total'])

# Compare skewness before vs after
print("Log-Transformed Skewness:", traffic_df['vehicle_count_total_log'].skew())

# Plot before vs after distribution
plt.figure(figsize=(12, 5))

plt.subplot(1, 2, 1)
sns.histplot(traffic_df['vehicle_count_total'], bins=30, kde=True)
plt.title("Original Vehicle Count Distribution")

plt.subplot(1, 2, 2)
sns.histplot(traffic_df['vehicle_count_total_log'], bins=30, kde=True, color="green")
plt.title("Log-Transformed Vehicle Count Distribution")

plt.tight_layout()
plt.show()



# ===================== BIVARIATE ANALYSIS =====================

# ---- Numeric vs Numeric: Correlation Heatmaps ----
plt.figure(figsize=(8, 6))
sns.heatmap(public_df.corr(numeric_only=True), annot=True, cmap="coolwarm")
plt.title("Correlation Heatmap - Public Transport")
plt.show()

plt.figure(figsize=(8, 6))
sns.heatmap(signal_df.corr(numeric_only=True), annot=True, cmap="coolwarm")
plt.title("Correlation Heatmap - Signal")
plt.show()

plt.figure(figsize=(8, 6))
sns.heatmap(traffic_df.corr(numeric_only=True), annot=True, cmap="coolwarm")
plt.title("Correlation Heatmap - Traffic Volume")
plt.show()

# ---- Numeric vs Numeric: Scatter Example ----
plt.figure(figsize=(6, 4))
sns.scatterplot(x="delay_minutes", y="scheduled_arrival_ts", data=public_df)
plt.title("Scatter: Delay Minutes vs Scheduled Arrival Time")
plt.show()

# ---- Categorical vs Numeric: Boxplot ----
plt.figure(figsize=(6, 4))
sns.boxplot(x="delay_category", y="delay_minutes", data=public_df)
plt.title("Delay Minutes by Delay Category")
plt.show()

# ---- Categorical vs Categorical: Crosstab Heatmap ----
if "delay_reason" in public_df.columns and "delay_category" in public_df.columns:
    cross_tab = pd.crosstab(public_df['delay_reason'], public_df['delay_category'])
    plt.figure(figsize=(10, 6))
    sns.heatmap(cross_tab, annot=True, fmt="d", cmap="YlGnBu")
    plt.title("Crosstab: Delay Reason vs Delay Category")
    plt.show()

# ---- Group-wise Mean (example: Traffic Volume by Vehicle Type) ----
plt.figure(figsize=(8, 5))
sns.barplot(x="vehicle_type", y="vehicle_count_total", data=traffic_df, estimator=np.mean, ci=None)
plt.title("Average Vehicle Count by Vehicle Type")
plt.show()


# ===================== SAVE CLEANED DATA =====================
public_df.to_csv("Public_Transport_Delay_Log.csv", index=False)
signal_df.to_csv("Signal_Timing_Config.csv", index=False)
traffic_df.to_csv("Traffic_Volume_Log.csv", index=False)
