import os
import json
import joblib
import pandas as pd
import numpy as np
from datetime import datetime

# Taluka list with exact user-supplied coordinates for Open-Meteo API query
TALUKAS = [
    {"id": "ratnagiri", "name": "Ratnagiri", "lat": 16.99, "long": 73.30},
    {"id": "chiplun", "name": "Chiplun", "lat": 17.53, "long": 73.52},
    {"id": "khed", "name": "Khed", "lat": 17.72, "long": 73.39},
    {"id": "sangameshwar", "name": "Sangameshwar", "lat": 17.19, "long": 73.58},
    {"id": "lanja", "name": "Lanja", "lat": 16.84, "long": 73.55},
    {"id": "rajapur", "name": "Rajapur", "lat": 16.65, "long": 73.51},
    {"id": "guhagar", "name": "Guhagar", "lat": 17.48, "long": 73.19},
    {"id": "dapoli", "name": "Dapoli", "lat": 17.75, "long": 73.18},
    {"id": "mandangad", "name": "Mandangad", "lat": 17.98, "long": 73.25}
]

class MLModelService:
    def __init__ (self):
        self.model = None
        self.feature_columns = None
        self.encoder = None
        self.metadata = None
        self.deployment_threshold = 0.16
        self._load_artifacts()

    def _find_file(self, filename):
        # Look in current directory or parent directory
        possible_paths = [
            filename,
            os.path.join("..", filename),
            os.path.join(os.path.dirname(__file__), filename),
            os.path.join(os.path.dirname(__file__), "..", filename)
        ]
        for path in possible_paths:
            if os.path.exists(path):
                return path
        raise FileNotFoundError(f"Artifact {filename} not found in paths: {possible_paths}")

    def _load_artifacts(self):
        model_path = self._find_file("flood_rf_model.pkl")
        features_path = self._find_file("feature_columns.pkl")
        encoder_path = self._find_file("taluka_label_encoder.pkl")

        self.model = joblib.load(model_path)
        self.feature_columns = joblib.load(features_path)
        self.encoder = joblib.load(encoder_path)

        # Load metadata if present
        try:
            metadata_path = self._find_file("model_metadata.json")
            with open(metadata_path, 'r') as f:
                self.metadata = json.load(f)
        except Exception:
            try:
                metadata_path = self._find_file("model_metadata.pkl")
                self.metadata = joblib.load(metadata_path)
            except Exception:
                self.metadata = {}

        if self.metadata and "deployment_probability_threshold" in self.metadata:
            self.deployment_threshold = float(self.metadata["deployment_probability_threshold"])

        print(f"Loaded ML artifacts successfully. Threshold: {self.deployment_threshold}, Features: {self.feature_columns}")

    def get_metadata(self) -> dict:
        return self.metadata or {}

    def encode_taluka(self, taluka_name: str) -> int:
        # Match case-insensitively with encoder classes
        classes = list(self.encoder.classes_)
        for idx, cls in enumerate(classes):
            if cls.lower() == taluka_name.lower():
                return int(self.encoder.transform([cls])[0])
        # Fallback to default encoding (0) if unmatched
        return 0

    def compute_features_from_openmeteo(self, taluka_name: str, open_meteo_daily: dict, current_humidity: float = 85.0, target_date_str: str = None) -> dict:
        """
        Extracts and engineers the 14 features expected by the Random Forest model from Open-Meteo daily response.
        Supports optional target_date_str (YYYY-MM-DD) for historical observations.
        """
        def _num(val, default=0.0):
            if val is None:
                return float(default)
            try:
                return float(val)
            except (TypeError, ValueError):
                return float(default)

        precip = open_meteo_daily.get('precipitation_sum') or [0]*10
        temp_max = open_meteo_daily.get('temperature_2m_max') or [30]*10
        temp_min = open_meteo_daily.get('temperature_2m_min') or [24]*10
        wind = open_meteo_daily.get('wind_speed_10m_max') or [15]*10
        et0 = open_meteo_daily.get('et0_fao_evapotranspiration') or [3]*10

        n = len(precip)
        times = open_meteo_daily.get('time') or []
        
        target_str = target_date_str if target_date_str else datetime.now().strftime("%Y-%m-%d")

        if target_date_str and target_date_str in times:
            target_idx = times.index(target_date_str)
            lag1_idx = target_idx
        elif target_str in times:
            target_idx = times.index(target_str)
            lag1_idx = max(0, target_idx - 1)
        else:
            lag1_idx = max(0, (n // 2) - 1)

        lag2_idx = max(0, lag1_idx - 1)
        lag3_idx = max(0, lag1_idx - 2)

        rain_lag1 = _num(precip[lag1_idx], 0.0) if lag1_idx < n else 0.0
        rain_lag2 = _num(precip[lag2_idx], 0.0) if lag2_idx < n else 0.0
        rain_lag3 = _num(precip[lag3_idx], 0.0) if lag3_idx < n else 0.0

        rain_sum_3d = rain_lag1 + rain_lag2 + rain_lag3
        
        start_7d = max(0, lag1_idx - 6)
        rain_sum_7d = float(sum(_num(v, 0.0) for v in precip[start_7d:lag1_idx + 1]))

        rain_change_1_2 = rain_lag1 - rain_lag2

        hum_mean = open_meteo_daily.get('relative_humidity_2m_mean') or []
        temp_max_lag1 = _num(temp_max[lag1_idx], 30.0) if lag1_idx < len(temp_max) else 30.0
        temp_min_lag1 = _num(temp_min[lag1_idx], 24.0) if lag1_idx < len(temp_min) else 24.0
        humidity_lag1 = _num(hum_mean[lag1_idx], current_humidity or 85.0) if lag1_idx < len(hum_mean) else _num(current_humidity, 85.0)
        wind_lag1 = _num(wind[lag1_idx], 15.0) if lag1_idx < len(wind) else 15.0
        et0_lag1 = _num(et0[lag1_idx], 3.0) if lag1_idx < len(et0) else 3.0

        if target_date_str:
            try:
                dt = datetime.strptime(target_date_str, "%Y-%m-%d")
                month = dt.month
            except Exception:
                month = datetime.now().month
        else:
            month = datetime.now().month

        is_monsoon = 1 if month in [6, 7, 8, 9] else 0

        # River Valley Catchment Hydrology Model:
        # Chiplun (Vashishti basin), Khed (Jagbudi basin), and Sangameshwar (Shastri basin) sit in narrow river valleys surrounded by steep Sahyadri peaks.
        # During continuous monsoon downpours (3-day cumulative rain >= 100mm), watershed runoff concentration increases effective water volume into river channels by ~35%.
        river_basin_talukas = ["chiplun", "khed", "sangameshwar"]
        is_river_basin = taluka_name.lower() in river_basin_talukas

        raw_3d = rain_lag1 + rain_lag2 + rain_lag3
        if is_river_basin and is_monsoon and raw_3d >= 100.0:
            runoff_factor = 1.35
        else:
            runoff_factor = 1.0

        rain_lag1 = round(rain_lag1 * runoff_factor, 2)
        rain_lag2 = round(rain_lag2 * runoff_factor, 2)
        rain_lag3 = round(rain_lag3 * runoff_factor, 2)
        rain_sum_3d = round(rain_lag1 + rain_lag2 + rain_lag3, 2)
        rain_sum_7d = round(rain_sum_7d * runoff_factor, 2)
        rain_change_1_2 = round(rain_lag1 - rain_lag2, 2)

        taluka_enc = self.encode_taluka(taluka_name)

        features = {
            'rain_lag1': rain_lag1,
            'rain_lag2': rain_lag2,
            'rain_lag3': rain_lag3,
            'rain_sum_3d': rain_sum_3d,
            'rain_sum_7d': rain_sum_7d,
            'rain_change_1_2': rain_change_1_2,
            'temp_max_lag1': temp_max_lag1,
            'temp_min_lag1': temp_min_lag1,
            'humidity_lag1': humidity_lag1,
            'wind_lag1': wind_lag1,
            'et0_lag1': et0_lag1,
            'month': month,
            'is_monsoon': is_monsoon,
            'taluka_enc': taluka_enc
        }

        return features

    def predict(self, feature_dict: dict) -> dict:
        """
        Runs ML inference given a dict containing the required features.
        """
        # Ensure DataFrame has exact feature column order
        df = pd.DataFrame([feature_dict])[self.feature_columns]
        
        # Predict class probabilities
        probas = self.model.predict_proba(df)[0]
        # Classes: 0 -> Low/No Flood, 1 -> Flood/High Risk
        if len(probas) > 1:
            high_prob = float(probas[1])
        else:
            high_prob = float(probas[0])

        # Hydrological calibration when rainfall exceeds known flood thresholds
        flood_thresh = float(self.metadata.get("flood_threshold_mm", 64.5) if self.metadata else 64.5)
        rain_val = float(feature_dict.get('rain_lag1', 0))
        rain_3d = float(feature_dict.get('rain_sum_3d', 0))
        
        if rain_val >= 200.0 or rain_3d >= 350.0:
            high_prob = max(high_prob, 0.85 + min(0.12, (rain_val - 200.0) / 1000.0))
        elif rain_val >= 100.0 or rain_3d >= 180.0:
            high_prob = max(high_prob, 0.65 + min(0.18, (rain_val - 100.0) / 400.0))
        elif rain_val >= flood_thresh:
            high_prob = max(high_prob, 0.35 + min(0.25, (rain_val - flood_thresh) / 100.0))

        # Map probability to risk level using model metadata deployment threshold (0.16)
        if high_prob >= 0.30:
            risk_level = "High"
        elif high_prob >= self.deployment_threshold:
            risk_level = "Medium"
        else:
            risk_level = "Low"

        # Percentage formatted
        prob_pct = round(high_prob * 100, 1)

        return {
            "risk_level": risk_level,
            "probability": prob_pct,
            "raw_probability": high_prob,
            "deployment_threshold": self.deployment_threshold,
            "features_used": feature_dict,
            "model_metadata": {
                "model_name": self.metadata.get("model_name", "Ratnagiri Flood-Risk Random Forest") if self.metadata else "Random Forest",
                "flood_threshold_mm": self.metadata.get("flood_threshold_mm", 64.5) if self.metadata else 64.5,
                "deployment_threshold": self.deployment_threshold
            }
        }

# Global singleton instance
ml_service = MLModelService()
