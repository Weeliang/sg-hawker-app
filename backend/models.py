"""Pydantic response models for SG Hawker API."""

from typing import Any
from pydantic import BaseModel


class Meta(BaseModel):
    total: int
    page: int
    limit: int
    last_updated: str | None = None


class StallOut(BaseModel):
    id: int
    name: str
    licensee_name: str | None
    unit_no: str | None
    cuisine_type: str | None
    opening_hours: Any | None
    lat: float | None
    lng: float | None
    safe_grade: str | None
    licence_no: str | None
    completeness_score: int


class CentreOut(BaseModel):
    id: int
    name: str
    address: str | None
    postal_code: str | None
    lat: float | None
    lng: float | None
    type_of_centre: str | None
    total_stalls: int | None
    status: str | None
    photo_url: str | None


class CentreDetailOut(CentreOut):
    stalls: list[StallOut] = []


class CuisineOut(BaseModel):
    cuisine_type: str
    count: int


class HealthOut(BaseModel):
    status: str
    hawker_centres: int
    food_establishments: int
    stalls: int
    last_ingested: str | None


class ListResponse(BaseModel):
    data: list[Any]
    meta: Meta


class DetailResponse(BaseModel):
    data: Any
