"""User data access repository."""

from typing import Optional

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.user import User


class UserRepository:
    def __init__(self, db: Session) -> None:
        self.db = db

    def get_by_id(self, user_id: int) -> Optional[User]:
        return self.db.get(User, user_id)

    def get_by_email(self, email: str) -> Optional[User]:
        return self.db.scalar(select(User).where(User.email == email.lower().strip()))

    def create(self, email: str, full_name: str, hashed_password: str, preferred_level: str = "Beginner") -> User:
        user = User(
            email=email.lower().strip(),
            full_name=full_name.strip(),
            hashed_password=hashed_password,
            preferred_level=preferred_level,
        )
        self.db.add(user)
        self.db.commit()
        self.db.refresh(user)
        return user

    def update(self, user: User, full_name: Optional[str] = None, preferred_level: Optional[str] = None) -> User:
        if full_name is not None:
            user.full_name = full_name.strip()
        if preferred_level is not None:
            user.preferred_level = preferred_level
        self.db.commit()
        self.db.refresh(user)
        return user
