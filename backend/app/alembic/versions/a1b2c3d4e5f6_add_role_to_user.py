"""Add role to user

Revision ID: a1b2c3d4e5f6
Revises: fe56fa70289e
Create Date: 2026-04-05 00:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'a1b2c3d4e5f6'
down_revision = 'fe56fa70289e'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        'user',
        sa.Column('role', sa.String(), nullable=False, server_default='member'),
    )
    # Migrate existing superusers to admin role
    op.execute("UPDATE \"user\" SET role = 'admin' WHERE is_superuser = true")
    op.drop_column('user', 'is_superuser')


def downgrade():
    op.add_column(
        'user',
        sa.Column('is_superuser', sa.Boolean(), nullable=False, server_default=sa.text('false')),
    )
    op.execute("UPDATE \"user\" SET is_superuser = true WHERE role = 'admin'")
    op.drop_column('user', 'role')
