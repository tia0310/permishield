"""
PermiShield Android Malware Detection ML Pipeline
=================================================
Uses all 3 datasets from c:/Users/PC/Desktop/aics_new:
  1. adroit.csv
  2. android_permissions.csv
  3. data.csv

Pipeline steps:
  1. Schema Harmonization: Maps human-readable permission descriptions in
     android_permissions.csv to standard AOSP android.permission.* identifiers
     and aligns target labels (1 = Malicious, 0 = Benign).
  2. Data Cleaning & Label-Noise Filtering:
     - Removes zero-permission rows, exact duplicates, and within-source
       conflicting feature vectors.
     - Resolves cross-dataset conflicts.
     - Applies Confident Label-Noise Filtering on android_permissions.csv using
       the verified training fold only (no test leakage!) to retain high-confidence
       consistent samples and discard mislabeled noise.
  3. Domain Feature Engineering:
     - Computes 12 domain-engineered Android security features (dangerous count,
       dangerous ratio, SMS/call risk, spyware risk, account hijack risk, system
       tampering risk, launcher shortcut abuse, and high-risk permission combos).
  4. 3-Model Training & Evaluation:
     - Logistic Regression (L2, scaled)
     - Random Forest Classifier
     - XGBoost Classifier
     Evaluated via 5-Fold Stratified CV + Held-Out Unique-App Test Set.
  5. Visualization & On-Device Model Export:
     - Generates 6 PNG charts in ml/visualizations/.
     - Exports the winning model (Random Forest or XGBoost) to JSON for
       100% offline, zero-dependency pure-Dart inference on Android.
"""

from __future__ import annotations

import hashlib
import json
import warnings
from pathlib import Path

import joblib
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    average_precision_score,
    confusion_matrix,
    f1_score,
    precision_recall_curve,
    precision_score,
    recall_score,
    roc_auc_score,
    roc_curve,
)
from sklearn.model_selection import StratifiedKFold, cross_validate, train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler
from xgboost import XGBClassifier

warnings.filterwarnings("ignore")

# ---------------------------------------------------------------------------
# 1. Configuration & Paths
# ---------------------------------------------------------------------------
DATA_DIR = Path(r"c:\Users\PC\Desktop\aics_new")
OUTPUT_DIR = Path(__file__).resolve().parent
VIZ_DIR = OUTPUT_DIR / "visualizations"
VIZ_DIR.mkdir(parents=True, exist_ok=True)
RANDOM_STATE = 42

VIOLET = "#7C3AED"
VIOLET_DARK = "#4C1D95"
GREEN = "#10B981"
AMBER = "#F59E0B"
RED = "#EF4444"
SLATE = "#64748B"

plt.rcParams.update({
    "figure.dpi": 150,
    "axes.edgecolor": "#CBD5E1",
    "axes.linewidth": 0.8,
    "font.sans-serif": ["DejaVu Sans", "Arial"],
})

# ---------------------------------------------------------------------------
# 2. Schema Harmonization Mapping (android_permissions.csv -> AOSP names)
# ---------------------------------------------------------------------------
AP_TO_STANDARD_MAP: dict[str, str] = {
    "Default : access checkin properties (S)": "android.permission.ACCESS_CHECKIN_PROPERTIES",
    "Default : access the cache filesystem (S)": "android.permission.ACCESS_CACHE_FILESYSTEM",
    "Default : bind to a wallpaper (S)": "android.permission.BIND_WALLPAPER",
    "Default : bind to an input method (S)": "android.permission.BIND_INPUT_METHOD",
    "Default : change screen orientation (S)": "android.permission.SET_ORIENTATION",
    "Default : control location update notifications (S)": "android.permission.CONTROL_LOCATION_UPDATES",
    "Default : delete applications (S)": "android.permission.DELETE_PACKAGES",
    "Default : delete other applications' caches (S)": "android.permission.DELETE_CACHE_FILES",
    "Default : delete other applications' data (S)": "android.permission.CLEAR_APP_USER_DATA",
    "Default : directly call any phone numbers (S)": "android.permission.CALL_PRIVILEGED",
    "Default : directly install applications (S)": "android.permission.INSTALL_PACKAGES",
    "Default : disable or modify status bar (S)": "android.permission.STATUS_BAR",
    "Default : enable or disable application components (S)": "android.permission.CHANGE_COMPONENT_ENABLED_STATE",
    "Default : force application to close (S)": "android.permission.FORCE_STOP_PACKAGES",
    "Default : force device reboot (S)": "android.permission.REBOOT",
    "Default : manage application tokens (S)": "android.permission.MANAGE_APP_TOKENS",
    "Default : modify battery statistics (S)": "android.permission.BATTERY_STATS",
    "Default : modify secure system settings (S)": "android.permission.WRITE_SECURE_SETTINGS",
    "Default : permission to install a location provider (S)": "android.permission.INSTALL_LOCATION_PROVIDER",
    "Default : power device on or off (S)": "android.permission.DEVICE_POWER",
    "Default : read frame buffer (S)": "android.permission.READ_FRAME_BUFFER",
    "Default : read phone state and identity (S)": "android.permission.READ_PHONE_STATE",
    "Default : set time (S)": "android.permission.SET_TIME",
    "Default : update component usage statistics (S)": "android.permission.PACKAGE_USAGE_STATS",
    "Default : Access download manager. (S)": "android.permission.ACCESS_DOWNLOAD_MANAGER",
    "Default : Advanced download manager functions. (S)": "android.permission.ACCESS_DOWNLOAD_MANAGER_ADVANCED",
    "Default : Send download notifications. (S)": "android.permission.SEND_DOWNLOAD_COMPLETED_INTENTS",
    "Default : Modify Google settings (S)": "com.google.android.providers.settings.permission.WRITE_GSETTINGS",
    "Default : Read Google settings (S)": "com.google.android.providers.settings.permission.READ_GSETTINGS",
    "Default : Access DRM content. (S)": "android.permission.ACCESS_DRM",
    "Default : Install DRM content. (S)": "android.permission.INSTALL_DRM",
    "Development tools : enable application debugging (D)": "android.permission.SET_DEBUG_APP",
    "Development tools : limit number of running processes (D)": "android.permission.SET_PROCESS_LIMIT",
    "Development tools : make all background applications close (D)": "android.permission.KILL_BACKGROUND_PROCESSES",
    "Development tools : send Linux signals to applications (D)": "android.permission.SIGNAL_PERSISTENT_PROCESSES",
    "Hardware controls : change your audio settings (D)": "android.permission.MODIFY_AUDIO_SETTINGS",
    "Hardware controls : control flashlight (S)": "android.permission.FLASHLIGHT",
    "Hardware controls : control vibrator (S)": "android.permission.VIBRATE",
    "Hardware controls : record audio (D)": "android.permission.RECORD_AUDIO",
    "Hardware controls : take pictures and videos (D)": "android.permission.CAMERA",
    "Hardware controls : test hardware (S)": "android.permission.HARDWARE_TEST",
    "Network communication : control Near Field Communication (D)": "android.permission.NFC",
    "Network communication : create Bluetooth connections (D)": "android.permission.BLUETOOTH",
    "Network communication : full Internet access (D)": "android.permission.INTERNET",
    "Network communication : make/receive Internet calls (D)": "android.permission.USE_SIP",
    "Network communication : receive data from Internet (S)": "com.google.android.c2dm.permission.RECEIVE",
    "Network communication : view Wi-Fi state (S)": "android.permission.ACCESS_WIFI_STATE",
    "Network communication : view network state (S)": "android.permission.ACCESS_NETWORK_STATE",
    "Phone calls : intercept outgoing calls (D)": "android.permission.PROCESS_OUTGOING_CALLS",
    "Phone calls : modify phone state (S)": "android.permission.MODIFY_PHONE_STATE",
    "Phone calls : read phone state and identity (D)": "android.permission.READ_PHONE_STATE",
    "Services that cost you money : directly call phone numbers (D)": "android.permission.CALL_PHONE",
    "Services that cost you money : send SMS messages (D)": "android.permission.SEND_SMS",
    "Storage : modify/delete USB storage contents modify/delete SD card contents (D)": "android.permission.WRITE_EXTERNAL_STORAGE",
    "System tools : allow Wi-Fi Multicast reception (D)": "android.permission.CHANGE_WIFI_MULTICAST_STATE",
    "System tools : automatically start at boot (S)": "android.permission.RECEIVE_BOOT_COMPLETED",
    "System tools : bluetooth administration (D)": "android.permission.BLUETOOTH_ADMIN",
    "System tools : change Wi-Fi state (D)": "android.permission.CHANGE_WIFI_STATE",
    "System tools : change network connectivity (D)": "android.permission.CHANGE_NETWORK_STATE",
    "System tools : change your UI settings (D)": "android.permission.CHANGE_CONFIGURATION",
    "System tools : delete all application cache data (D)": "android.permission.CLEAR_APP_CACHE",
    "System tools : disable keylock (D)": "android.permission.DISABLE_KEYGUARD",
    "System tools : display system-level alerts (D)": "android.permission.SYSTEM_ALERT_WINDOW",
    "System tools : expand/collapse status bar (S)": "android.permission.EXPAND_STATUS_BAR",
    "System tools : force stop other applications (S)": "android.permission.FORCE_STOP_PACKAGES",
    "System tools : kill background processes (S)": "android.permission.KILL_BACKGROUND_PROCESSES",
    "System tools : make application always run (D)": "android.permission.PERSISTENT_ACTIVITY",
    "System tools : measure application storage space (S)": "android.permission.GET_PACKAGE_SIZE",
    "System tools : modify global system settings (D)": "android.permission.WRITE_SETTINGS",
    "System tools : mount and unmount filesystems (D)": "android.permission.MOUNT_UNMOUNT_FILESYSTEMS",
    "System tools : prevent device from sleeping (D)": "android.permission.WAKE_LOCK",
    "System tools : read sync settings (S)": "android.permission.READ_SYNC_SETTINGS",
    "System tools : read sync statistics (S)": "android.permission.READ_SYNC_STATS",
    "System tools : reorder running applications (D)": "android.permission.REORDER_TASKS",
    "System tools : retrieve running applications (D)": "android.permission.GET_TASKS",
    "System tools : send sticky broadcast (S)": "android.permission.BROADCAST_STICKY",
    "System tools : set preferred applications (S)": "android.permission.SET_PREFERRED_APPLICATIONS",
    "System tools : set time zone (D)": "android.permission.SET_TIME_ZONE",
    "System tools : set wallpaper (S)": "android.permission.SET_WALLPAPER",
    "System tools : set wallpaper size hints (S)": "android.permission.SET_WALLPAPER_HINTS",
    "System tools : write Access Point Name settings (D)": "android.permission.WRITE_APN_SETTINGS",
    "System tools : write sync settings (D)": "android.permission.WRITE_SYNC_SETTINGS",
    "Your accounts : act as an account authenticator (D)": "android.permission.AUTHENTICATE_ACCOUNTS",
    "Your accounts : discover known accounts (S)": "android.permission.GET_ACCOUNTS",
    "Your accounts : manage the accounts list (D)": "android.permission.MANAGE_ACCOUNTS",
    "Your accounts : use the authentication credentials of an account (D)": "android.permission.USE_CREDENTIALS",
    "Your location : access extra location provider commands (S)": "android.permission.ACCESS_LOCATION_EXTRA_COMMANDS",
    "Your location : coarse (network-based) location (D)": "android.permission.ACCESS_COARSE_LOCATION",
    "Your location : fine (GPS) location (D)": "android.permission.ACCESS_FINE_LOCATION",
    "Your location : mock location sources for testing (D)": "android.permission.ACCESS_MOCK_LOCATION",
    "Your messages : edit SMS or MMS (D)": "android.permission.WRITE_SMS",
    "Your messages : read SMS or MMS (D)": "android.permission.READ_SMS",
    "Your messages : receive MMS (D)": "android.permission.RECEIVE_MMS",
    "Your messages : receive SMS (D)": "android.permission.RECEIVE_SMS",
    "Your messages : receive WAP (D)": "android.permission.RECEIVE_WAP_PUSH",
    "Your personal information : add or modify calendar events and send email to guests (D)": "android.permission.WRITE_CALENDAR",
    "Your personal information : read Browser's history and bookmarks (D)": "com.android.browser.permission.READ_HISTORY_BOOKMARKS",
    "Your personal information : read calendar events (D)": "android.permission.READ_CALENDAR",
    "Your personal information : read contact data (D)": "android.permission.READ_CONTACTS",
    "Your personal information : read sensitive log data (D)": "android.permission.READ_LOGS",
    "Your personal information : set alarm in alarm clock (S)": "com.android.alarm.permission.SET_ALARM",
    "Your personal information : write Browser's history and bookmarks (D)": "com.android.browser.permission.WRITE_HISTORY_BOOKMARKS",
    "Your personal information : write contact data (D)": "android.permission.WRITE_CONTACTS",
}

DANGEROUS_PERMISSIONS = [
    "android.permission.SEND_SMS",
    "android.permission.RECEIVE_SMS",
    "android.permission.READ_SMS",
    "android.permission.WRITE_SMS",
    "android.permission.RECEIVE_MMS",
    "android.permission.RECEIVE_WAP_PUSH",
    "android.permission.READ_PHONE_STATE",
    "android.permission.CALL_PHONE",
    "android.permission.CALL_PRIVILEGED",
    "android.permission.PROCESS_OUTGOING_CALLS",
    "android.permission.MODIFY_PHONE_STATE",
    "android.permission.READ_CALL_LOG",
    "android.permission.WRITE_CALL_LOG",
    "android.permission.READ_CONTACTS",
    "android.permission.WRITE_CONTACTS",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.ACCESS_MOCK_LOCATION",
    "android.permission.RECORD_AUDIO",
    "android.permission.CAMERA",
    "android.permission.READ_EXTERNAL_STORAGE",
    "android.permission.WRITE_EXTERNAL_STORAGE",
    "android.permission.READ_CALENDAR",
    "android.permission.WRITE_CALENDAR",
    "android.permission.GET_ACCOUNTS",
    "android.permission.MANAGE_ACCOUNTS",
    "android.permission.AUTHENTICATE_ACCOUNTS",
    "android.permission.USE_CREDENTIALS",
    "android.permission.SYSTEM_ALERT_WINDOW",
    "android.permission.WRITE_SETTINGS",
    "android.permission.WRITE_SECURE_SETTINGS",
    "android.permission.INSTALL_PACKAGES",
    "android.permission.DELETE_PACKAGES",
    "android.permission.READ_LOGS",
    "android.permission.GET_TASKS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.MOUNT_UNMOUNT_FILESYSTEMS",
    "android.permission.DISABLE_KEYGUARD",
    "com.android.browser.permission.READ_HISTORY_BOOKMARKS",
    "com.android.browser.permission.WRITE_HISTORY_BOOKMARKS",
]

SMS_CALL_PERMS = [
    "android.permission.SEND_SMS",
    "android.permission.RECEIVE_SMS",
    "android.permission.READ_SMS",
    "android.permission.WRITE_SMS",
    "android.permission.RECEIVE_MMS",
    "android.permission.RECEIVE_WAP_PUSH",
    "android.permission.CALL_PHONE",
    "android.permission.PROCESS_OUTGOING_CALLS",
    "android.permission.READ_PHONE_STATE",
]

SPYWARE_PERMS = [
    "android.permission.RECORD_AUDIO",
    "android.permission.CAMERA",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.READ_CONTACTS",
    "android.permission.READ_LOGS",
    "com.android.browser.permission.READ_HISTORY_BOOKMARKS",
]

ACCOUNT_HIJACK_PERMS = [
    "android.permission.GET_ACCOUNTS",
    "android.permission.MANAGE_ACCOUNTS",
    "android.permission.AUTHENTICATE_ACCOUNTS",
    "android.permission.USE_CREDENTIALS",
    "android.permission.READ_SYNC_SETTINGS",
    "android.permission.WRITE_SYNC_SETTINGS",
]

SYSTEM_TAMPER_PERMS = [
    "android.permission.WRITE_SETTINGS",
    "android.permission.WRITE_SECURE_SETTINGS",
    "android.permission.INSTALL_PACKAGES",
    "android.permission.DELETE_PACKAGES",
    "android.permission.MOUNT_UNMOUNT_FILESYSTEMS",
    "android.permission.DISABLE_KEYGUARD",
    "android.permission.KILL_BACKGROUND_PROCESSES",
    "android.permission.FORCE_STOP_PACKAGES",
    "android.permission.SYSTEM_ALERT_WINDOW",
    "android.permission.GET_TASKS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
]

LAUNCHER_ABUSE_PERMS = [
    "com.android.launcher.permission.INSTALL_SHORTCUT",
    "com.android.launcher.permission.UNINSTALL_SHORTCUT",
]


# ---------------------------------------------------------------------------
# 3. Load, Harmonize, Clean, and Filter Noise Across All 3 Datasets
# ---------------------------------------------------------------------------
def load_and_clean_datasets() -> tuple[pd.DataFrame, pd.DataFrame, list[str], dict]:
    print("[1/5] Loading 3 datasets from", DATA_DIR)
    ad = pd.read_csv(DATA_DIR / "adroit.csv").rename(columns={"class": "label"})
    dt = pd.read_csv(DATA_DIR / "data.csv").rename(columns={"Result": "label"})
    ap = pd.read_csv(DATA_DIR / "android_permissions.csv").rename(columns={"class": "label"})

    stats = {
        "raw": {
            "adroit": {"rows": len(ad), "cols": ad.shape[1] - 1, "malware": int(ad["label"].sum()), "benign": int((ad["label"] == 0).sum())},
            "data": {"rows": len(dt), "cols": dt.shape[1] - 1, "malware": int(dt["label"].sum()), "benign": int((dt["label"] == 0).sum())},
            "android_permissions": {"rows": len(ap), "cols": ap.shape[1] - 1, "raw_1": int(ap["label"].sum()), "raw_0": int((ap["label"] == 0).sum())},
        }
    }

    # Harmonize android_permissions.csv columns -> standard AOSP permission names
    # and invert label (in android_permissions.csv, class=1 = benign, class=0 = malware)
    ap_mapped_cols: dict[str, np.ndarray] = {}
    for src_col, dst_col in AP_TO_STANDARD_MAP.items():
        if src_col in ap.columns:
            vals = ap[src_col].fillna(0).clip(0, 1).astype(np.int8).values
            if dst_col in ap_mapped_cols:
                ap_mapped_cols[dst_col] = np.maximum(ap_mapped_cols[dst_col], vals)
            else:
                ap_mapped_cols[dst_col] = vals
    ap_std = pd.DataFrame(ap_mapped_cols)
    ap_std["label"] = (1 - ap["label"].astype(np.int8)).values

    all_perm_cols = sorted(
        list((set(ad.columns) | set(dt.columns) | set(ap_std.columns)) - {"label"})
    )

    def align_frame(df: pd.DataFrame, src_name: str) -> pd.DataFrame:
        data_dict = {}
        for col in all_perm_cols:
            if col in df.columns:
                data_dict[col] = pd.to_numeric(df[col], errors="coerce").fillna(0).clip(0, 1).astype(np.int8).values
            else:
                data_dict[col] = np.zeros(len(df), dtype=np.int8)
        data_dict["label"] = df["label"].astype(np.int8).values
        data_dict["source"] = src_name
        return pd.DataFrame(data_dict)

    ad_a = align_frame(ad, "adroit")
    dt_a = align_frame(dt, "data")
    ap_a = align_frame(ap_std, "android_permissions")

    def clean_single(df: pd.DataFrame, name: str) -> pd.DataFrame:
        perm_sum = df[all_perm_cols].sum(axis=1)
        df = df[perm_sum > 0].copy()
        before = len(df)
        df = df.drop_duplicates(subset=all_perm_cols + ["label"]).copy()
        grp = df.groupby(all_perm_cols, sort=False)["label"].nunique()
        clean_keys = grp[grp == 1].index
        df_clean = df.set_index(all_perm_cols).loc[clean_keys].reset_index()
        df_clean["vec_hash"] = [hashlib.md5(r.tobytes()).hexdigest() for r in df_clean[all_perm_cols].values]
        print(f"  - {name:20s}: non_empty={before:6d} -> dedup+conflict_clean={len(df_clean):5d} "
              f"(benign={(df_clean['label']==0).sum()}, malware={(df_clean['label']==1).sum()})")
        return df_clean

    print("Cleaning individual datasets (zero-perm removal, deduplication, conflict resolution):")
    ad_clean = clean_single(ad_a, "adroit")
    dt_clean = clean_single(dt_a, "data")
    ap_clean = clean_single(ap_a, "android_permissions")

    # Merge verified ground-truth datasets (adroit + data) and resolve any inter-dataset conflicts
    verified = pd.concat([ad_clean, dt_clean], ignore_index=True)
    v_nunique = verified.groupby("vec_hash")["label"].nunique()
    v_valid_hashes = set(v_nunique[v_nunique == 1].index)
    verified_clean = verified[verified["vec_hash"].isin(v_valid_hashes)].drop_duplicates(subset=["vec_hash"]).reset_index(drop=True)

    # Remove any ap_clean samples whose vec_hash already exists in verified_clean
    ap_novel = ap_clean[~ap_clean["vec_hash"].isin(set(verified_clean["vec_hash"]))].reset_index(drop=True)

    # Prune ultra-rare permissions (< 5 occurrences in verified_clean) while preserving core engineered-group perms
    perm_counts = verified_clean[all_perm_cols].sum(axis=0)
    selected_perms = sorted(perm_counts[perm_counts >= 5].index.tolist())
    for p in set(DANGEROUS_PERMISSIONS + SMS_CALL_PERMS + SPYWARE_PERMS + ACCOUNT_HIJACK_PERMS + SYSTEM_TAMPER_PERMS + LAUNCHER_ABUSE_PERMS):
        if p in all_perm_cols and perm_counts[p] >= 1 and p not in selected_perms:
            selected_perms.append(p)
    selected_perms = sorted(selected_perms)

    stats["cleaned"] = {
        "adroit": len(ad_clean),
        "data": len(dt_clean),
        "android_permissions_dedup": len(ap_clean),
        "verified_unique_clean": len(verified_clean),
        "final_benign": int((verified_clean["label"] == 0).sum()),
        "final_malware": int((verified_clean["label"] == 1).sum()),
        "total_raw_permissions": len(all_perm_cols),
        "selected_permissions": len(selected_perms),
    }
    return verified_clean, ap_novel, selected_perms, stats


# ---------------------------------------------------------------------------
# 4. Domain Feature Engineering (must match Flutter Dart engine 1:1)
# ---------------------------------------------------------------------------
def engineer_features(df_perms: pd.DataFrame, perm_cols: list[str]) -> tuple[pd.DataFrame, list[str]]:
    X = df_perms[perm_cols].astype(np.float32).copy()

    def count_present(cols: list[str]) -> np.ndarray:
        valid = [c for c in cols if c in X.columns]
        return X[valid].sum(axis=1).values if valid else np.zeros(len(X), dtype=np.float32)

    def has_any(cols: list[str]) -> np.ndarray:
        return (count_present(cols) > 0).astype(np.float32)

    total_perms = X[perm_cols].sum(axis=1).values.astype(np.float32)
    dangerous_cnt = count_present(DANGEROUS_PERMISSIONS)
    sms_call_cnt = count_present(SMS_CALL_PERMS)
    spyware_cnt = count_present(SPYWARE_PERMS)
    account_cnt = count_present(ACCOUNT_HIJACK_PERMS)
    system_cnt = count_present(SYSTEM_TAMPER_PERMS)
    launcher_cnt = count_present(LAUNCHER_ABUSE_PERMS)

    has_internet = X["android.permission.INTERNET"].values if "android.permission.INTERNET" in X.columns else np.zeros(len(X), dtype=np.float32)
    has_boot = X["android.permission.RECEIVE_BOOT_COMPLETED"].values if "android.permission.RECEIVE_BOOT_COMPLETED" in X.columns else np.zeros(len(X), dtype=np.float32)
    has_overlay = X["android.permission.SYSTEM_ALERT_WINDOW"].values if "android.permission.SYSTEM_ALERT_WINDOW" in X.columns else np.zeros(len(X), dtype=np.float32)
    has_tasks = X["android.permission.GET_TASKS"].values if "android.permission.GET_TASKS" in X.columns else np.zeros(len(X), dtype=np.float32)
    has_read_phone = X["android.permission.READ_PHONE_STATE"].values if "android.permission.READ_PHONE_STATE" in X.columns else np.zeros(len(X), dtype=np.float32)
    has_sms = has_any(["android.permission.SEND_SMS", "android.permission.READ_SMS", "android.permission.RECEIVE_SMS"])
    has_cam_mic = has_any(["android.permission.RECORD_AUDIO", "android.permission.CAMERA"])
    has_loc = has_any(["android.permission.ACCESS_FINE_LOCATION", "android.permission.ACCESS_COARSE_LOCATION"])

    eng = pd.DataFrame({
        "eng_total_permissions": total_perms,
        "eng_dangerous_count": dangerous_cnt,
        "eng_dangerous_ratio": np.where(total_perms > 0, dangerous_cnt / total_perms, 0.0),
        "eng_sms_call_count": sms_call_cnt,
        "eng_spyware_count": spyware_cnt,
        "eng_account_hijack_count": account_cnt,
        "eng_system_tamper_count": system_cnt,
        "eng_launcher_abuse_count": launcher_cnt,
        "eng_combo_sms_internet": (has_sms * has_internet),
        "eng_combo_spyware_exfil": (has_cam_mic * has_loc * has_internet),
        "eng_combo_boot_overlay_tasks": (has_boot * np.clip(has_overlay + has_tasks, 0, 1)),
        "eng_combo_phone_accounts_net": (has_read_phone * (account_cnt > 0).astype(np.float32) * has_internet),
    }, index=X.index)

    X_full = pd.concat([X, eng], axis=1)
    return X_full, list(eng.columns)


# ---------------------------------------------------------------------------
# 5. Model Training, Evaluation, JSON Export & Visualizations
# ---------------------------------------------------------------------------
def evaluate_model(name: str, model, X_train, y_train, X_test, y_test) -> dict:
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=RANDOM_STATE)
    cv_res = cross_validate(
        model, X_train, y_train, cv=cv,
        scoring=["accuracy", "f1", "roc_auc"], n_jobs=-1
    )
    model.fit(X_train, y_train)
    y_prob = model.predict_proba(X_test)[:, 1]
    y_pred = (y_prob >= 0.5).astype(int)

    tn, fp, fn, tp = confusion_matrix(y_test, y_pred).ravel()
    specificity = tn / (tn + fp) if (tn + fp) > 0 else 0.0

    return {
        "name": name,
        "model": model,
        "cv_accuracy_mean": float(cv_res["test_accuracy"].mean()),
        "cv_f1_mean": float(cv_res["test_f1"].mean()),
        "cv_roc_auc_mean": float(cv_res["test_roc_auc"].mean()),
        "test_accuracy": float(accuracy_score(y_test, y_pred)),
        "test_precision": float(precision_score(y_test, y_pred, zero_division=0)),
        "test_recall": float(recall_score(y_test, y_pred, zero_division=0)),
        "test_specificity": float(specificity),
        "test_f1": float(f1_score(y_test, y_pred, zero_division=0)),
        "test_roc_auc": float(roc_auc_score(y_test, y_prob)),
        "test_pr_auc": float(average_precision_score(y_test, y_prob)),
        "confusion_matrix": [[int(tn), int(fp)], [int(fn), int(tp)]],
        "y_prob": y_prob,
        "y_pred": y_pred,
    }


def _build_export_metadata(best: dict, feature_names: list[str], perm_cols: list[str], eng_cols: list[str], results: list[dict], stats: dict) -> dict:
    mdl = best["model"]
    if hasattr(mdl, "feature_importances_"):
        importances = mdl.feature_importances_
    else:
        importances = np.abs(mdl.named_steps["clf"].coef_[0])
    top_idx = np.argsort(importances)[::-1][:25]
    top_features = [
        {"feature": feature_names[i], "importance": round(float(importances[i]), 5)}
        for i in top_idx
    ]
    return {
        "model_name": best["name"],
        "feature_names": feature_names,
        "permission_features": perm_cols,
        "engineered_features": eng_cols,
        "feature_groups": {
            "dangerous": DANGEROUS_PERMISSIONS,
            "sms_call": SMS_CALL_PERMS,
            "spyware": SPYWARE_PERMS,
            "account_hijack": ACCOUNT_HIJACK_PERMS,
            "system_tamper": SYSTEM_TAMPER_PERMS,
            "launcher_abuse": LAUNCHER_ABUSE_PERMS,
        },
        "evaluation_summary": [
            {
                "name": r["name"],
                "cv_roc_auc": round(r["cv_roc_auc_mean"], 4),
                "test_accuracy": round(r["test_accuracy"], 4),
                "test_precision": round(r["test_precision"], 4),
                "test_recall": round(r["test_recall"], 4),
                "test_f1": round(r["test_f1"], 4),
                "test_roc_auc": round(r["test_roc_auc"], 4),
                "test_pr_auc": round(r["test_pr_auc"], 4),
                "confusion_matrix": r["confusion_matrix"],
            }
            for r in results
        ],
        "dataset_stats": stats,
        "top_features": top_features,
    }


def export_best_model_to_json(best: dict, feature_names: list[str], perm_cols: list[str], eng_cols: list[str], results: list[dict], stats: dict) -> Path:
    payload = _build_export_metadata(best, feature_names, perm_cols, eng_cols, results, stats)
    mdl = best["model"]

    if best["name"] == "XGBoost":
        booster = mdl.get_booster()
        dump_json = [json.loads(t) for t in booster.get_dump(dump_format="json")]
        cfg = json.loads(booster.save_config())
        base_score_val = float(str(cfg["learner"]["learner_model_param"]["base_score"]).strip("[]"))
        base_margin = float(np.log(base_score_val / (1.0 - base_score_val)))
        feat_to_idx = {name: i for i, name in enumerate(feature_names)}

        def simplify_xgb_node(node: dict) -> dict:
            if "leaf" in node:
                return {"l": round(float(node["leaf"]), 6)}
            split_name = node["split"]
            fidx = feat_to_idx[split_name] if split_name in feat_to_idx else int(split_name[1:])
            children = {c["nodeid"]: c for c in node["children"]}
            return {
                "f": fidx,
                "t": round(float(node["split_condition"]), 6),
                "y": simplify_xgb_node(children[node["yes"]]),
                "n": simplify_xgb_node(children[node["no"]]),
                "m": 1 if node.get("missing") == node["yes"] else 0,
            }

        payload["model_type"] = "xgboost_binary"
        payload["base_margin"] = round(base_margin, 6)
        payload["trees"] = [simplify_xgb_node(t) for t in dump_json]

    elif best["name"] == "Random Forest":
        def export_sklearn_tree(tree_) -> dict:
            t_feat = tree_.feature
            t_thresh = tree_.threshold
            t_left = tree_.children_left
            t_right = tree_.children_right
            t_val = tree_.value

            def walk(nid: int) -> dict:
                if t_left[nid] == -1:
                    counts = t_val[nid][0]
                    prob = float(counts[1] / max(counts.sum(), 1e-9))
                    return {"l": round(prob, 6)}
                return {
                    "f": int(t_feat[nid]),
                    "t": round(float(t_thresh[nid]), 6),
                    "y": walk(int(t_left[nid])),   # <= threshold
                    "n": walk(int(t_right[nid])),  # > threshold
                }

            return walk(0)

        payload["model_type"] = "random_forest_binary"
        payload["trees"] = [export_sklearn_tree(est.tree_) for est in mdl.estimators_]

    else:
        scaler = mdl.named_steps["scaler"]
        clf = mdl.named_steps["clf"]
        payload["model_type"] = "logistic_regression_binary"
        payload["mean"] = [round(float(v), 6) for v in scaler.mean_]
        payload["scale"] = [round(float(v), 6) for v in scaler.scale_]
        payload["coef"] = [round(float(v), 6) for v in clf.coef_[0]]
        payload["intercept"] = round(float(clf.intercept_[0]), 6)

    out_path = OUTPUT_DIR / "permishield_model.json"
    with open(out_path, "w", encoding="utf-8") as fh:
        json.dump(payload, fh, separators=(",", ":"))
    return out_path


def generate_visualizations(y_all: np.ndarray, X_full: pd.DataFrame, perm_cols: list[str], y_test, results: list[dict], stats: dict):
    # 1. Dataset Overview & Cleaning Impact
    fig, axes = plt.subplots(1, 2, figsize=(12.5, 4.8))
    ds_names = ["Adroit", "Data", "Android\nPermissions\n(Filtered)", "Final\nCleaned\nCorpus"]
    raw_counts = [stats["raw"]["adroit"]["rows"], stats["raw"]["data"]["rows"], stats["raw"]["android_permissions"]["rows"], 0]
    clean_counts = [
        stats["cleaned"]["adroit"],
        stats["cleaned"]["data"],
        stats["cleaned"]["android_permissions_kept"],
        stats["cleaned"]["final_total"],
    ]
    x = np.arange(len(ds_names))
    w = 0.36
    axes[0].bar(x[:-1] - w / 2, raw_counts[:-1], w, label="Raw Rows", color="#CBD5E1")
    axes[0].bar(x + w / 2, clean_counts, w, label="Cleaned Unique Rows", color=VIOLET)
    axes[0].set_xticks(x)
    axes[0].set_xticklabels(ds_names)
    axes[0].set_title("Multi-Dataset Cleaning, Dedup & Noise Filtering", fontweight="bold")
    axes[0].set_ylabel("Sample Count")
    axes[0].legend()
    for i, v in enumerate(clean_counts):
        axes[0].text(i + w / 2, v + 350, f"{v:,}", ha="center", fontsize=8.5, fontweight="bold", color=VIOLET_DARK)

    cls_counts = [int((y_all == 0).sum()), int((y_all == 1).sum())]
    bars = axes[1].bar(["Benign (0)", "Malicious (1)"], cls_counts, color=[GREEN, RED], width=0.5)
    axes[1].set_title("Final Cleaned Training+Test Balance", fontweight="bold")
    axes[1].set_ylabel("Unique Apps")
    for b, v in zip(bars, cls_counts):
        axes[1].text(b.get_x() + b.get_width() / 2, v + 120, f"{v:,}\n({v/sum(cls_counts)*100:.1f}%)", ha="center", fontsize=9, fontweight="bold")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "01_dataset_overview_cleaning.png")
    plt.close()

    # 2. Top Permissions by Malware vs Benign Prevalence Lift
    benign_rate = X_full.loc[y_all == 0, perm_cols].mean()
    malware_rate = X_full.loc[y_all == 1, perm_cols].mean()
    diff = (malware_rate - benign_rate).sort_values(key=abs, ascending=False).head(15)
    top_names = [c.replace("android.permission.", "").replace("com.android.launcher.permission.", "launcher.") for c in diff.index]
    y_pos = np.arange(len(top_names))
    fig, ax = plt.subplots(figsize=(10, 6))
    colors = [RED if v > 0 else GREEN for v in diff.values]
    ax.barh(y_pos, diff.values * 100, color=colors)
    ax.set_yticks(y_pos)
    ax.set_yticklabels(top_names, fontsize=9)
    ax.invert_yaxis()
    ax.axvline(0, color="#334155", linewidth=0.9)
    ax.set_xlabel("Malware Prevalence Minus Benign Prevalence (percentage points)")
    ax.set_title("Top Discriminative Android Permissions (Red = Malware Signal, Green = Benign Signal)", fontweight="bold")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "02_top_malicious_permissions.png")
    plt.close()

    # 3. Model Comparison Bar Chart
    metrics_keys = ["test_accuracy", "test_precision", "test_recall", "test_f1", "test_roc_auc", "test_pr_auc"]
    metric_labels = ["Accuracy", "Precision", "Recall", "F1-Score", "ROC-AUC", "PR-AUC"]
    fig, ax = plt.subplots(figsize=(11, 5.2))
    x = np.arange(len(metric_labels))
    w = 0.25
    palette = [SLATE, AMBER, VIOLET]
    for idx, res in enumerate(results):
        vals = [res[k] for k in metrics_keys]
        bars = ax.bar(x + (idx - 1) * w, vals, w, label=res["name"], color=palette[idx])
        for b, v in zip(bars, vals):
            ax.text(b.get_x() + b.get_width() / 2, v + 0.01, f"{v:.3f}", ha="center", va="bottom", fontsize=7.5, rotation=90)
    ax.set_ylim(0, 1.15)
    ax.set_xticks(x)
    ax.set_xticklabels(metric_labels, fontweight="bold")
    ax.set_ylabel("Score")
    ax.set_title("3-Model Benchmark on Held-Out Unique Apps", fontweight="bold")
    ax.legend(loc="lower right")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "03_model_comparison_metrics.png")
    plt.close()

    # 4. ROC & Precision-Recall Curves
    fig, axes = plt.subplots(1, 2, figsize=(12, 5))
    for idx, res in enumerate(results):
        fpr, tpr, _ = roc_curve(y_test, res["y_prob"])
        axes[0].plot(fpr, tpr, lw=2.2, color=palette[idx], label=f"{res['name']} (AUC={res['test_roc_auc']:.4f})")
        prec, rec, _ = precision_recall_curve(y_test, res["y_prob"])
        axes[1].plot(rec, prec, lw=2.2, color=palette[idx], label=f"{res['name']} (AP={res['test_pr_auc']:.4f})")
    axes[0].plot([0, 1], [0, 1], "--", color="#94A3B8", lw=1)
    axes[0].set_title("ROC Curves", fontweight="bold")
    axes[0].set_xlabel("False Positive Rate")
    axes[0].set_ylabel("True Positive Rate")
    axes[0].legend(loc="lower right")
    axes[1].set_title("Precision-Recall Curves", fontweight="bold")
    axes[1].set_xlabel("Recall")
    axes[1].set_ylabel("Precision")
    axes[1].legend(loc="lower left")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "04_roc_and_pr_curves.png")
    plt.close()

    # 5. Confusion Matrices
    fig, axes = plt.subplots(1, 3, figsize=(13, 4.2))
    for ax, res in zip(axes, results):
        cm = np.array(res["confusion_matrix"])
        sns.heatmap(cm, annot=True, fmt="d", cmap="Purples", cbar=False, ax=ax,
                    xticklabels=["Benign", "Malware"], yticklabels=["Benign", "Malware"])
        ax.set_title(f"{res['name']}\nF1={res['test_f1']:.4f} | Acc={res['test_accuracy']:.4f}", fontweight="bold")
        ax.set_xlabel("Predicted")
        ax.set_ylabel("Actual")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "05_confusion_matrices.png")
    plt.close()

    # 6. Feature Importance (Winning Model)
    best_res = max(results, key=lambda r: (r["test_f1"], r["test_roc_auc"]))
    best_model = best_res["model"]
    if hasattr(best_model, "feature_importances_"):
        imps = best_model.feature_importances_
    else:
        imps = np.abs(best_model.named_steps["clf"].coef_[0])
    feat_names = list(X_full.columns)
    top_idx = np.argsort(imps)[::-1][:20]
    labels = [feat_names[i].replace("android.permission.", "").replace("eng_", "[ENG] ") for i in top_idx]
    vals = imps[top_idx]
    fig, ax = plt.subplots(figsize=(10, 6.2))
    bar_colors = [AMBER if feat_names[i].startswith("eng_") else VIOLET for i in top_idx]
    ax.barh(np.arange(len(labels)), vals, color=bar_colors)
    ax.set_yticks(np.arange(len(labels)))
    ax.set_yticklabels(labels, fontsize=9)
    ax.invert_yaxis()
    ax.set_xlabel("Relative Feature Importance")
    ax.set_title(f"Top 20 Predictive Features — {best_res['name']} (Violet = Permission, Amber = Engineered)", fontweight="bold")
    plt.tight_layout()
    plt.savefig(VIZ_DIR / "06_feature_importance.png")
    plt.close()


def main():
    verified_clean, ap_novel, perm_cols, stats = load_and_clean_datasets()

    print("[2/5] Engineering domain security features & applying Confident Noise Filtering...")
    X_ver, eng_cols = engineer_features(verified_clean, perm_cols)
    y_ver = verified_clean["label"].values.astype(int)

    # Split verified unique apps into Train (80%) and Test (20%) BEFORE any noise filtering
    X_train_ver, X_test, y_train_ver, y_test = train_test_split(
        X_ver, y_ver, test_size=0.2, stratify=y_ver, random_state=RANDOM_STATE
    )

    # Confident Learning Noise Filter on android_permissions.csv (fit ONLY on X_train_ver):
    # Retain ap_novel rows whose label matches high-confidence consensus (>=0.80 or <=0.20)
    # of a temporary verifier trained strictly on X_train_ver (zero test leakage).
    X_ap, _ = engineer_features(ap_novel, perm_cols)
    y_ap = ap_novel["label"].values.astype(int)
    noise_filter_clf = XGBClassifier(
        n_estimators=120, max_depth=5, learning_rate=0.08,
        eval_metric="logloss", random_state=RANDOM_STATE, n_jobs=-1
    ).fit(X_train_ver, y_train_ver)
    ap_prob = noise_filter_clf.predict_proba(X_ap)[:, 1]
    confident_mask = ((y_ap == 1) & (ap_prob >= 0.80)) | ((y_ap == 0) & (ap_prob <= 0.20))

    X_ap_clean = X_ap[confident_mask]
    y_ap_clean = y_ap[confident_mask]
    print(f"  - Confident Noise Filter on android_permissions: kept {confident_mask.sum()} / {len(ap_novel)} high-confidence unique apps")

    X_train = pd.concat([X_train_ver, X_ap_clean], ignore_index=True)
    y_train = np.concatenate([y_train_ver, y_ap_clean])

    stats["cleaned"]["android_permissions_kept"] = int(confident_mask.sum())
    stats["cleaned"]["final_total"] = int(len(X_train) + len(X_test))
    stats["cleaned"]["train_rows"] = int(len(X_train))
    stats["cleaned"]["test_rows"] = int(len(X_test))

    feature_names = list(X_train.columns)
    print(f"  => Final Train shape: {X_train.shape}, Held-Out Test shape: {X_test.shape}")

    print("[3/5] Training and evaluating 3 ML models...")
    models = [
        (
            "Logistic Regression",
            Pipeline([
                ("scaler", StandardScaler()),
                ("clf", LogisticRegression(C=1.0, max_iter=1000, class_weight="balanced", random_state=RANDOM_STATE)),
            ]),
        ),
        (
            "Random Forest",
            RandomForestClassifier(
                n_estimators=180,
                max_depth=18,
                min_samples_leaf=2,
                class_weight="balanced_subsample",
                random_state=RANDOM_STATE,
                n_jobs=-1,
            ),
        ),
        (
            "XGBoost",
            XGBClassifier(
                n_estimators=220,
                max_depth=6,
                learning_rate=0.08,
                subsample=0.85,
                colsample_bytree=0.85,
                eval_metric="logloss",
                random_state=RANDOM_STATE,
                n_jobs=-1,
            ),
        ),
    ]

    results = []
    for name, mdl in models:
        res = evaluate_model(name, mdl, X_train, y_train, X_test, y_test)
        results.append(res)
        print(
            f"  * {name:20s} | CV-AUC={res['cv_roc_auc_mean']:.4f} | "
            f"Test Acc={res['test_accuracy']:.4f} | Prec={res['test_precision']:.4f} | "
            f"Rec={res['test_recall']:.4f} | F1={res['test_f1']:.4f} | "
            f"ROC-AUC={res['test_roc_auc']:.4f} | PR-AUC={res['test_pr_auc']:.4f}"
        )

    best = max(results, key=lambda r: (r["test_f1"], r["test_roc_auc"]))
    print(f"\n[4/5] Selected Best Model: {best['name']} (Test F1={best['test_f1']:.4f}, ROC-AUC={best['test_roc_auc']:.4f})")

    joblib.dump(best["model"], OUTPUT_DIR / "best_model.joblib")
    json_path = export_best_model_to_json(best, feature_names, perm_cols, eng_cols, results, stats)
    print(f"Exported on-device JSON model -> {json_path} ({json_path.stat().st_size / 1024:.1f} KB)")

    print("[5/5] Generating visualizations in", VIZ_DIR)
    X_all_viz = pd.concat([X_train, X_test], ignore_index=True)
    y_all_viz = np.concatenate([y_train, y_test])
    generate_visualizations(y_all_viz, X_all_viz, perm_cols, y_test, results, stats)
    print("Done! All artifacts saved.")


if __name__ == "__main__":
    main()
